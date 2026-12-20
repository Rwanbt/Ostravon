"""Small JSONL-recording MCP client for the OST-TECH-02 Blender qualification."""
from __future__ import annotations

import base64
import hashlib
import json
import os
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client


class MCPBlenderClient:
    """Drive a local `mcp-for-blender` stdio server against a live Blender addon."""

    def __init__(self, python_executable: str, transcript_path: Path, stderr_log: Path,
                 host: str = "localhost", port: int = 9876):
        self.python_executable = python_executable
        self.transcript_path = transcript_path
        self.stderr_log = stderr_log
        self.host = host
        self.port = port
        self._session: ClientSession | None = None
        self._stdio_cm = None
        self._session_cm = None
        self._errlog = None
        self._transcript = None
        self._call_index = 0
        self._session_start = 0.0

    def _environment(self) -> dict[str, str]:
        env = os.environ.copy()
        env.update({
            "DISABLE_TELEMETRY": "true",
            "BLENDER_MCP_DISABLE_TELEMETRY": "true",
            "MCP_DISABLE_TELEMETRY": "true",
            "BLENDER_HOST": self.host,
            "BLENDER_PORT": str(self.port),
            "BLENDER_MCP_SAFE_MODE": "1",
        })
        return env

    async def __aenter__(self):
        self.transcript_path.parent.mkdir(parents=True, exist_ok=True)
        self.stderr_log.parent.mkdir(parents=True, exist_ok=True)
        self._errlog = self.stderr_log.open("w", encoding="utf-8")
        self._transcript = self.transcript_path.open("w", encoding="utf-8")
        self._session_start = time.perf_counter()
        params = StdioServerParameters(
            command=self.python_executable,
            args=["-m", "blender_mcp"],
            env=self._environment(),
        )
        self._stdio_cm = stdio_client(params, errlog=self._errlog)
        read, write = await self._stdio_cm.__aenter__()
        self._session_cm = ClientSession(read, write)
        self._session = await self._session_cm.__aenter__()
        await self._session.initialize()
        return self

    async def __aexit__(self, exc_type, exc, tb):
        try:
            if self._session_cm is not None:
                await self._session_cm.__aexit__(exc_type, exc, tb)
        finally:
            if self._stdio_cm is not None:
                await self._stdio_cm.__aexit__(exc_type, exc, tb)
            if self._transcript is not None:
                self._transcript.flush()
                self._transcript.close()
            if self._errlog is not None:
                self._errlog.close()
        return False

    async def list_tools(self) -> list[dict[str, Any]]:
        assert self._session is not None
        result = await self._session.list_tools()
        return [{"name": tool.name, "description": (tool.description or "").splitlines()[0][:160]}
                for tool in result.tools]

    @staticmethod
    def _texts(result) -> list[str]:
        return [block.text for block in result.content if getattr(block, "type", "") == "text"]

    async def call_text(self, tool_name: str, arguments: dict[str, Any], step: str,
                        record_code: bool = False) -> dict[str, Any]:
        assert self._session is not None
        assert self._transcript is not None
        self._call_index += 1
        started_wall = datetime.now(timezone.utc).isoformat()
        started = time.perf_counter()
        error = ""
        texts: list[str] = []
        is_error = False
        try:
            result = await self._session.call_tool(tool_name, arguments)
            is_error = bool(getattr(result, "isError", False))
            texts = self._texts(result)
        except Exception as exc:  # boundary: record and re-raise with context
            error = "%s: %s" % (type(exc).__name__, exc)
        elapsed = time.perf_counter() - started
        entry: dict[str, Any] = {
            "index": self._call_index,
            "step": step,
            "tool": tool_name,
            "started_utc": started_wall,
            "duration_s": round(elapsed, 4),
            "success": error == "" and not is_error,
            "error": error,
            "arguments": self._summarize_arguments(arguments, record_code),
            "response_text": "\n".join(texts),
            "response_chars": sum(len(text) for text in texts),
        }
        self._transcript.write(json.dumps(entry, ensure_ascii=False) + "\n")
        self._transcript.flush()
        if error:
            raise RuntimeError("MCP call %s failed: %s" % (tool_name, error))
        return entry

    async def call_image(self, tool_name: str, arguments: dict[str, Any], step: str,
                         output_paths: list[Path]) -> dict[str, Any]:
        assert self._session is not None
        assert self._transcript is not None
        self._call_index += 1
        started_wall = datetime.now(timezone.utc).isoformat()
        started = time.perf_counter()
        error = ""
        texts: list[str] = []
        saved_paths: list[str] = []
        is_error = False
        try:
            result = await self._session.call_tool(tool_name, arguments)
            is_error = bool(getattr(result, "isError", False))
            texts = self._texts(result)
            image_blocks = [block for block in result.content if getattr(block, "type", "") == "image"]
            for index, block in enumerate(image_blocks):
                if index >= len(output_paths):
                    break
                output_paths[index].parent.mkdir(parents=True, exist_ok=True)
                raw = block.data
                if isinstance(raw, str):
                    raw = base64.b64decode(raw)
                output_paths[index].write_bytes(bytes(raw))
                saved_paths.append(str(output_paths[index]))
        except Exception as exc:  # boundary: record and re-raise with context
            error = "%s: %s" % (type(exc).__name__, exc)
        elapsed = time.perf_counter() - started
        entry: dict[str, Any] = {
            "index": self._call_index,
            "step": step,
            "tool": tool_name,
            "started_utc": started_wall,
            "duration_s": round(elapsed, 4),
            "success": error == "" and not is_error,
            "error": error,
            "arguments": self._summarize_arguments(arguments, False),
            "response_text": "\n".join(texts)[:3000],
            "response_chars": sum(len(text) for text in texts),
            "saved_images": saved_paths,
        }
        self._transcript.write(json.dumps(entry, ensure_ascii=False) + "\n")
        self._transcript.flush()
        if error:
            raise RuntimeError("MCP image call %s failed: %s" % (tool_name, error))
        return entry

    @staticmethod
    def _summarize_arguments(arguments: dict[str, Any], record_code: bool) -> dict[str, Any]:
        summary: dict[str, Any] = {}
        for key, value in arguments.items():
            if key == "code" and isinstance(value, str):
                summary["code_chars"] = len(value)
                summary["code_sha256"] = hashlib.sha256(value.encode("utf-8")).hexdigest()
                if record_code:
                    summary["code"] = value
                else:
                    summary["code_preview"] = value[:240]
            else:
                summary[key] = value
        return summary
