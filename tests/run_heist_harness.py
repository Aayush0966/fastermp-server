#!/usr/bin/env python3
"""Run tests/heist_harness.lua without a Lua install, via the lupa package.

Usage from repo root:
    pip install lupa
    python3 tests/run_heist_harness.py
"""
import pathlib
import sys

try:
    from lupa import LuaRuntime
except ImportError:
    sys.exit("lupa not installed: pip install lupa (or run the .lua file with Lua 5.4)")

root = pathlib.Path(__file__).resolve().parent.parent
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(f'package.path = package.path')
import os

os.chdir(root)
lua.execute((root / "tests" / "heist_harness.lua").read_text())
