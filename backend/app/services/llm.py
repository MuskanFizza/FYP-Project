"""
Ollama access. `chat_json` asks the model for strict JSON and parses it
defensively (small local models occasionally wrap JSON in prose).
"""

import json
import logging
import re

from fastapi import HTTPException
from ollama import Client

from ..config import settings

log = logging.getLogger("curio.llm")
_client = Client(host=settings.ollama_host, timeout=180.0)


def _options(
    temperature: float,
    num_ctx: int | None = None,
    num_predict: int | None = None,
) -> dict:
    options = {
        "num_ctx": num_ctx or 2048,
        "temperature": temperature,
    }
    if num_predict is not None:
        options["num_predict"] = num_predict
    return options


def chat_text(system: str, user: str, temperature: float = 0.3) -> str:
    try:
        response = _client.chat(
            model=settings.ollama_model,
            messages=[{"role": "system", "content": system}, {"role": "user", "content": user}],
            options=_options(temperature),
        )
    except Exception as exc:  # connection refused, model missing, ...
        log.exception("Ollama request failed")
        raise HTTPException(503, "The AI study service is unavailable right now. Please try again later.") from exc
    return response["message"]["content"].strip()


def _parse_json(text: str):
    cleaned = re.sub(
        r"```(?:json)?\s*(.*?)```",
        r"\1",
        text,
        flags=re.IGNORECASE | re.DOTALL,
    ).strip()
    if cleaned.startswith("["):
        array_match = re.search(r"\[.*\]", cleaned, re.DOTALL)
        if array_match:
            cleaned = array_match.group(0)
    object_match = re.search(r"\{.*\}", cleaned, re.DOTALL)
    if object_match and not cleaned.startswith("["):
        cleaned = object_match.group(0)
    elif not cleaned.startswith("["):
        array_match = re.search(r"\[.*\]", cleaned, re.DOTALL)
        if array_match:
            cleaned = array_match.group(0)
    return json.loads(cleaned)


def chat_json(
    system: str,
    user: str,
    temperature: float = 0.2,
    retries: int = 1,
    *,
    keep_alive: str | None = None,
    num_ctx: int | None = None,
    num_predict: int | None = None,
):
    """Return parsed JSON (dict/list) or raise 502 if the model never produced valid JSON."""
    for attempt in range(retries + 1):
        try:
            request = {
                "model": settings.ollama_model,
                "messages": [
                    {"role": "system", "content": system},
                    {"role": "user", "content": user},
                ],
                "format": "json",
                "options": _options(temperature, num_ctx, num_predict),
            }
            if keep_alive is not None:
                request["keep_alive"] = keep_alive
            response = _client.chat(
                **request,
            )
        except Exception as exc:
            log.exception("Ollama request failed")
            raise HTTPException(503, "The AI study service is unavailable right now. Please try again later.") from exc
        try:
            parsed = _parse_json(response["message"]["content"])
            return parsed
        except json.JSONDecodeError:
            log.warning("Model returned invalid JSON (attempt %s)", attempt + 1)
    raise HTTPException(502, "The AI model returned an unexpected response. Please try again.")


def build_context(chunks: list[dict], max_chars: int) -> str:
    """Join chunks ([p.N] tagged) up to max_chars, sampling evenly from long documents."""
    if not chunks:
        return ""
    total = sum(len(c["text"]) for c in chunks)
    if total > max_chars:
        step = total / max_chars
        picked, budget = [], 0
        for i in range(0, len(chunks), max(1, int(step))):
            picked.append(chunks[i])
            budget += len(chunks[i]["text"])
            if budget >= max_chars:
                break
        chunks = picked
    parts = []
    for c in chunks:
        page = f"[p.{c['page']}] " if c.get("page") else ""
        heading = f"({c['heading']}) " if c.get("heading") else ""
        parts.append(f"{page}{heading}{c['text']}")
    return "\n\n".join(parts)[:max_chars]