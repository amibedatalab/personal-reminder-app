import hashlib
import secrets
import time
from uuid import uuid4

from fastapi import Depends, FastAPI, HTTPException, Response
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.security import HTTPBearer
from jwt import InvalidTokenError
from pydantic import BaseModel, EmailStr, Field, SecretStr, field_validator
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError, SQLAlchemyError

from . import security
from .config import settings
from .database import Account, LoginSession, connect


class Credentials(BaseModel):
    email: EmailStr = Field(max_length=254)
    password: SecretStr = Field(min_length=12, max_length=256)


class Signup(Credentials):
    full_name: str = Field(min_length=1, max_length=120)

    @field_validator("full_name")
    @classmethod
    def normalize(cls, value):
        if not value.strip():
            raise ValueError("Full name required")
        return value.strip()


class Refresh(BaseModel):
    refresh_token: SecretStr = Field(min_length=32, max_length=256)


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


def create_app():
    url, secret = settings()
    sessions = connect(url)
    api = FastAPI(title="Roomi accounts", version="1.1")

    @api.get("/healthz", include_in_schema=False)
    def health():
        return {"status": "ok"}

    @api.exception_handler(RequestValidationError)
    async def invalid_input(request, exc):
        return JSONResponse({"detail": "Check email, name and password format"}, status_code=422)

    def session():
        with sessions() as db:
            yield db

    @api.get("/readyz", include_in_schema=False)
    def ready(db=Depends(session)):
        # Validate schema access without reading account or session records.
        try:
            for table in (Account, LoginSession):
                db.execute(select(table.id).limit(0))
        except SQLAlchemyError:
            return JSONResponse({"status": "unavailable"}, status_code=503)
        return {"status": "ready"}

    def unauthorized():
        return HTTPException(401, "Invalid or expired credentials", headers={"WWW-Authenticate": "Bearer"})

    def current(token=Depends(HTTPBearer(auto_error=False)), db=Depends(session)):
        if not token:
            raise unauthorized()
        try:
            claims = security.decode(token.credentials, secret)
        except InvalidTokenError:
            raise unauthorized() from None
        active = db.get(LoginSession, claims["sid"])
        if not active or active.account_id != claims["sub"] or active.expires <= time.time():
            raise unauthorized()
        return active

    def issue(db, account, response, active=None):
        refresh = secrets.token_urlsafe(48)
        if active is None:
            active = LoginSession(id=str(uuid4()), account_id=account.id,
                                  expires=int(time.time()) + 30 * 86400)
            db.add(active)
        active.refresh_digest = digest(refresh)
        db.commit()
        response.headers["Cache-Control"] = "no-store"
        return {"access_token": security.issue(account, active.id, secret),
                "refresh_token": refresh, "token_type": "bearer",
                "expires_in": security.TTL, "account_id": account.id}

    @api.post("/v1/auth/signup", status_code=201)
    def signup(body: Signup, response: Response, db=Depends(session)):
        account = Account(id=str(uuid4()), email=body.email.lower(), full_name=body.full_name,
                          password_hash=security.hasher.hash(body.password.get_secret_value()))
        db.add(account)
        try:
            db.flush()
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, "Email already registered") from None
        return issue(db, account, response)

    @api.post("/v1/auth/login")
    def login(body: Credentials, response: Response, db=Depends(session)):
        account = db.scalar(select(Account).where(Account.email == body.email.lower()))
        if not security.verify(account, body.password.get_secret_value()):
            raise unauthorized()
        return issue(db, account, response)

    @api.post("/v1/auth/refresh")
    def refresh(body: Refresh, response: Response, db=Depends(session)):
        active = db.scalar(select(LoginSession).where(
            LoginSession.refresh_digest == digest(body.refresh_token.get_secret_value())
        ).with_for_update())
        if not active or active.expires <= time.time():
            raise unauthorized()
        return issue(db, db.get(Account, active.account_id), response, active)

    @api.get("/v1/me")
    def profile(active=Depends(current), db=Depends(session)):
        account = db.get(Account, active.account_id)
        return {"id": account.id, "full_name": account.full_name, "email": account.email}

    @api.post("/v1/auth/logout", status_code=204)
    def logout(active=Depends(current), db=Depends(session)):
        db.delete(active)
        db.commit()
        return Response(status_code=204)

    return api
