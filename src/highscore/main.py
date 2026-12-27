"""High score API plus the static frontend."""

import os
import sqlite3
from contextlib import closing
from pathlib import Path

from fastapi import FastAPI
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field, field_validator

STATIC = Path(__file__).parent / "static"


class Score(BaseModel):
    name: str = Field(max_length=20)
    score: int = Field(ge=0, le=200, strict=True)

    @field_validator("name")
    @classmethod
    def not_blank(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("name must not be blank")
        return value


def create_app(db_path: str | None = None) -> FastAPI:
    db = db_path or os.environ.get("DB_PATH", "scores.db")

    def query(sql: str, args: tuple = ()) -> list[tuple]:
        with closing(sqlite3.connect(db)) as con, con:
            return con.execute(sql, args).fetchall()

    query(
        "CREATE TABLE IF NOT EXISTS scores "
        "(id INTEGER PRIMARY KEY, name TEXT NOT NULL, score INTEGER NOT NULL)"
    )
    app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)

    @app.get("/api/scores")
    def top_scores() -> list[Score]:
        rows = query("SELECT name, score FROM scores ORDER BY score DESC, id LIMIT 10")
        return [Score(name=name, score=score) for name, score in rows]

    @app.post("/api/scores", status_code=201)
    def add_score(entry: Score) -> Score:
        query("INSERT INTO scores (name, score) VALUES (?, ?)", (entry.name, entry.score))
        return entry

    app.mount("/", StaticFiles(directory=STATIC, html=True))
    return app
