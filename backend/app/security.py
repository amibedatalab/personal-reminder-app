from datetime import datetime, timezone
from uuid import uuid4
import jwt
from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError

hasher = PasswordHasher()
dummy = hasher.hash(str(uuid4()))
ISSUER = "roomi-api"
AUDIENCE = "roomi-mobile"
TTL = 900


def verify(account, password):
    try:
        return hasher.verify(account.password_hash if account else dummy, password) and account is not None
    except VerifyMismatchError:
        return False


def issue(account, session_id, secret):
    now = int(datetime.now(timezone.utc).timestamp())
    claims = dict(sub=account.id, sid=session_id, iat=now, exp=now + TTL,
                  iss=ISSUER, aud=AUDIENCE, jti=str(uuid4()))
    return jwt.encode(claims, secret, algorithm="HS256")


def decode(token, secret):
    return jwt.decode(token, secret, algorithms=["HS256"], issuer=ISSUER, audience=AUDIENCE,
                      options={"require": ["sub", "exp", "iat", "sid", "jti"]})
