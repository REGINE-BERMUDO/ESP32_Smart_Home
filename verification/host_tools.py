"""Use an installed GCC toolchain; override its bin directory with HOST_TOOLCHAIN_BIN."""
import os
import shutil
from pathlib import Path
Import("env")
tool_bin = os.environ.get("HOST_TOOLCHAIN_BIN")
if not tool_bin and os.name == "nt" and Path("C:/msys64/ucrt64/bin/gcc.exe").is_file():
    tool_bin = "C:/msys64/ucrt64/bin"
if tool_bin:
    env.PrependENVPath("PATH", tool_bin)
    env.Replace(CC=str(Path(tool_bin) / "gcc"), CXX=str(Path(tool_bin) / "g++"))
if not shutil.which("gcc", path=env["ENV"]["PATH"]):
    raise RuntimeError("Install host GCC or set HOST_TOOLCHAIN_BIN to its bin directory.")
