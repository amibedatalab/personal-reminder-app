from uuid import uuid4
from fastapi import Depends, FastAPI, HTTPException, Response
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.security import HTTPBearer
from jwt import InvalidTokenError
from pydantic import BaseModel, Field, SecretStr
from sqlalchemy import select, update
from sqlalchemy.exc import IntegrityError

from . import security
from .config import settings
from .database import Account, connect


class Credentials(BaseModel):
    username: str = Field(pattern=r"^[a-zA-Z0-9_.-]{3,64}$")
    password: SecretStr = Field(min_length=12, max_length=256)


def create_app():
    url, secret = settings()
    sessions = connect(url)
    api = FastAPI(title="Roomi accounts", version="1.0")

    @api.exception_handler(RequestValidationError)
    async def invalid_input(request, exc):
        return JSONResponse({"detail": "Invalid account credentials format"}, status_code=422)

    def session():
        with sessions() as db:
            yield db

    def unauthorized():
        return HTTPException(401, "Invalid or expired credentials", headers={"WWW-Authenticate": "Bearer"})

    def current(token=Depends(HTTPBearer(auto_error=False)), db=Depends(session)):
        if not token:
            raise unauthorized()
        try:
            claims = security.decode(token.credentials, secret)
        except InvalidTokenError:
            raise unauthorized() from None
        account = db.get(Account, claims["sub"])
        if not account or account.version != claims["ver"]:
            raise unauthorized()
        return account

    @api.post("/v1/auth/register", status_code=201)
    def register(body: Credentials, db=Depends(session)):
        account = Account(id=str(uuid4()), username=body.username.lower(),
                          password_hash=security.hasher.hash(body.password.get_secret_value()))
        db.add(account)
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, "Username unavailable") from None
        return {"id": account.id, "username": account.username}

    @api.post("/v1/auth/login")
    def login(body: Credentials, response: Response, db=Depends(session)):
        account = db.scalar(select(Account).where(Account.username == body.username.lower()))
        if not security.verify(account, body.password.get_secret_value()):
            raise unauthorized()
        response.headers["Cache-Control"] = "no-store"
        return {"access_token": security.issue(account, secret), "token_type": "bearer",
                "expires_in": security.TTL}

    @api.get("/v1/me")
    def profile(account=Depends(current)):
        return {"id": account.id, "username": account.username}

    @api.post("/v1/auth/logout", status_code=204)
    def logout(account=Depends(current), db=Depends(session)):
        db.execute(update(Account).where(Account.id == account.id).values(version=Account.version + 1))
        db.commit()
        return Response(status_code=204)

    return api
