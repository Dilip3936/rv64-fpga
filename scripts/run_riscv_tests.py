#!/usr/bin/env python3
"""Build and simulate pinned upstream RV32UI or RV64UI tests (not ACT4 certification)."""

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import struct
import subprocess
import sys
import tarfile
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / "outputs" / "riscv-tests"
ADAPTER = ROOT / "tb" / "riscv_tests"
COMMIT = "3df703cd52d5f0d8224e3c50bf03c6cb70efff98"
ARCHIVE_SHA256 = "26f60be0c065cae656e1bd6c23677693461d8c78380ae654ec2dceb770282981"
URL = f"https://codeload.github.com/riscv-software-src/riscv-tests/tar.gz/{COMMIT}"
MEM_BYTES = 4096
UNSUPPORTED = {
    "fence_i": "requires Zifencei and execution of modified instruction memory",
    "ma_data": "misaligned/cross-row access behavior is unsupported",
}


def run(command, log, cwd=ROOT, timeout=60):
    result = subprocess.run(command, cwd=cwd, text=True, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, timeout=timeout)
    log.write_text(result.stdout)
    if result.returncode:
        raise RuntimeError(f"Command failed ({result.returncode}); see {log}\n{result.stdout[-3000:]}")
    return result.stdout


def upstream_sources(suite):
    archive = WORK / "upstream.tar.gz"
    if not archive.exists():
        print(f"Downloading upstream riscv-tests {COMMIT}", flush=True)
        with urllib.request.urlopen(URL, timeout=60) as response:
            content = response.read()
        if hashlib.sha256(content).hexdigest() != ARCHIVE_SHA256:
            raise RuntimeError("Downloaded upstream archive checksum mismatch")
        archive.write_bytes(content)
    if hashlib.sha256(archive.read_bytes()).hexdigest() != ARCHIVE_SHA256:
        raise RuntimeError(f"Upstream archive checksum mismatch: {archive}")

    source = WORK / "upstream"
    manifest = {}
    with tarfile.open(archive) as package:
        for member in package.getmembers():
            parts = PurePosixPath(member.name).parts
            relative = PurePosixPath(*parts[1:])
            name = str(relative)
            wanted = name in ("LICENSE", "README.md") or name.startswith(
                ("isa/rv64ui/", "isa/rv32ui/", "isa/macros/scalar/"))
            if not member.isfile() or not wanted or ".." in relative.parts:
                continue
            content = package.extractfile(member).read()
            destination = source / name
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(content)
            manifest[name] = hashlib.sha256(content).hexdigest()
    (WORK / "source-sha256.json").write_text(json.dumps(manifest, indent=2) + "\n")
    (WORK / "upstream-commit.txt").write_text(COMMIT + "\n")
    tests = sorted(PurePosixPath(name).stem for name in manifest
                   if PurePosixPath(name).parent == PurePosixPath("isa", suite)
                   and name.endswith(".S"))
    return source, tests


def elf_sections(path, xlen):
    """Read little-endian ELF sections, including zero-initialized NOBITS."""
    content = path.read_bytes()
    if xlen == 32:
        elf_class, table_format, table_offset, counts_offset, section_format = (
            1, "<I", 32, 46, "<IIIIIIIIII")
    else:
        elf_class, table_format, table_offset, counts_offset, section_format = (
            2, "<Q", 40, 58, "<IIQQQQIIQQ")
    if content[:6] != b"\x7fELF" + bytes((elf_class, 1)):
        raise RuntimeError(f"Expected ELF{xlen} little-endian file: {path}")
    table = struct.unpack_from(table_format, content, table_offset)[0]
    entry_size, count, names_index = struct.unpack_from("<HHH", content, counts_offset)
    headers = [struct.unpack_from(section_format, content, table + i * entry_size)
               for i in range(count)]
    names_header = headers[names_index]
    names = content[names_header[4]:names_header[4] + names_header[5]]
    sections = {}
    for header in headers:
        name = names[header[0]:].split(b"\0", 1)[0].decode()
        sections[name] = {
            "address": header[3], "size": header[5], "flags": header[2],
            "data": b"" if header[1] == 8 else content[header[4]:header[4] + header[5]],
        }
    return sections


def write_hex(path, content, width, fill):
    content += fill * ((MEM_BYTES - len(content)) // len(fill))
    path.write_text("".join(f"{int.from_bytes(content[i:i + width], 'little'):0{width * 2}x}\n"
                            for i in range(0, MEM_BYTES, width)))


def build_test(name, source, directory, xlen):
    directory.mkdir(parents=True, exist_ok=True)
    elf = directory / f"{name}.elf"
    abi = "ilp32" if xlen == 32 else "lp64"
    run([
        "clang", f"--target=riscv{xlen}-unknown-elf", f"-march=rv{xlen}i", f"-mabi={abi}",
        "-nostdlib", "-mno-relax", "-fuse-ld=lld",
        f"-I{ADAPTER}", f"-I{source / 'isa/macros/scalar'}",
        f"-Wl,-T,{ADAPTER / 'link.ld'}", "-Wl,--no-relax", "-Wl,--no-check-sections",
        str(source / "isa" / f"rv{xlen}ui" / f"{name}.S"), "-o", str(elf),
    ], directory / "compile.log")
    sections = elf_sections(elf, xlen)
    for section_name, section in sections.items():
        if section["flags"] & 2 and section["size"] and section_name not in (".text", ".data", ".bss"):
            raise RuntimeError(f"Unexpected allocated section {section_name}")
    text = sections[".text"]
    data_end = max((sections[key]["address"] + sections[key]["size"]
                    for key in (".data", ".bss") if key in sections), default=0)
    if text["size"] > MEM_BYTES or data_end > MEM_BYTES:
        return None, f"text={text['size']} bytes, data extent={data_end} bytes; limit={MEM_BYTES} each"
    if text["address"] != 0 or text["size"] % 4:
        raise RuntimeError("Instruction image must start at zero and contain whole words")
    data = bytearray(MEM_BYTES)
    for key in (".data", ".bss"):
        section = sections.get(key)
        if section:
            start = section["address"]
            data[start:start + len(section["data"])] = section["data"]
    write_hex(directory / "imem.hex", text["data"], 4, b"\x13\x00\x00\x00")
    write_hex(directory / "dmem.hex", bytes(data), 8, b"\x00")
    symbols_text = run(["llvm-nm", "--defined-only", str(elf)], directory / "symbols.log")
    symbols = {fields[2]: int(fields[0], 16) for line in symbols_text.splitlines()
               if len(fields := line.split()) == 3}
    pass_pc, fail_pc = symbols["test_pass"], symbols["test_fail"]
    if symbols["_start"] != 0 or pass_pc == fail_pc or any(
            pc % 4 or not 0 <= pc < text["size"] for pc in (pass_pc, fail_pc)):
        raise RuntimeError("Invalid entry or completion markers")
    metadata = {"pass_pc": pass_pc, "fail_pc": fail_pc, "text_bytes": text["size"],
                "data_bytes": data_end}
    (directory / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n")
    return metadata, None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tests", nargs="*", help="test names, e.g. add lw; default: selected suite")
    parser.add_argument("--xlen", type=int, choices=(32, 64), default=64, help="ISA width (default: 64)")
    parser.add_argument("--max-cycles", type=int, default=20000)
    args = parser.parse_args()
    if args.max_cycles <= 0:
        parser.error("--max-cycles must be positive")
    for tool in ("clang", "ld.lld", "llvm-nm", "iverilog", "vvp"):
        if not shutil.which(tool):
            raise RuntimeError(f"Required tool not found: {tool}")
    suite = f"rv{args.xlen}ui"
    # Keep the default output paths and don't overwrite RV64 images with RV32 builds.
    work = WORK / suite if args.xlen == 32 else WORK
    work.mkdir(parents=True, exist_ok=True)
    source, available = upstream_sources(suite)
    selected = sorted(set(args.tests)) if args.tests else available
    if not selected or set(selected) - set(available):
        raise RuntimeError(f"Unknown/empty test selection: {sorted(set(selected) - set(available))}")

    simulator = work / "riscv_tests.vvp"
    run(["iverilog", "-g2012", "-I", str(ROOT), "-s", "riscv_tests_tb",
         "-o", str(simulator), *map(str, sorted((ROOT / "src").glob("*.sv"))),
         str(ROOT / "tb/riscv_tests_tb.sv")], work / "iverilog.log")
    # Satisfy the existing RTL initializer in an isolated simulation directory.
    runtime = work / "runtime"
    (runtime / "tb").mkdir(parents=True, exist_ok=True)
    (runtime / "tb/program.hex").write_text("00000013\n" * (MEM_BYTES // 4))
    results = []
    for name in selected:
        result = {"test": name}
        try:
            if name in UNSUPPORTED:
                result.update(status="UNSUPPORTED", reason=UNSUPPORTED[name])
            else:
                directory = work / "build" / name
                metadata, reason = build_test(name, source, directory, args.xlen)
                if reason:
                    result.update(status="SIZE_BLOCKED", reason=reason)
                else:
                    output = run([
                        "vvp", str(simulator), f"+test={name}",
                        *(["+rv32"] if args.xlen == 32 else []),
                        f"+imem={directory / 'imem.hex'}", f"+dmem={directory / 'dmem.hex'}",
                        f"+pass_pc={metadata['pass_pc']:x}", f"+fail_pc={metadata['fail_pc']:x}",
                        f"+max_cycles={args.max_cycles}",
                    ], directory / "run.log", cwd=runtime, timeout=30)
                    match = re.search(rf"^PASS {re.escape(name)} cycles=(\d+)$", output, re.MULTILINE)
                    if not match or re.search(r"ERROR|FATAL|FAIL|TIMEOUT", output):
                        raise RuntimeError(f"Missing/invalid pass result; see {directory / 'run.log'}")
                    result.update(status="PASS", cycles=int(match[1]), **metadata)
        except (RuntimeError, subprocess.TimeoutExpired) as error:
            result.update(status="FAIL", reason=str(error))
        results.append(result)
        detail = f"cycles={result['cycles']}" if result["status"] == "PASS" else result["reason"]
        print(f"{result['status']:12} {name:10} {detail}", flush=True)

    counts = {status: sum(result["status"] == status for result in results)
              for status in ("PASS", "FAIL", "UNSUPPORTED", "SIZE_BLOCKED")}
    summary = {"upstream_commit": COMMIT, "archive_sha256": ARCHIVE_SHA256,
               "xlen": args.xlen, "max_cycles": args.max_cycles, "counts": counts, "results": results}
    (work / "results.json").write_text(json.dumps(summary, indent=2) + "\n")
    print("\n" + " | ".join(f"{status}: {count}" for status, count in counts.items()))
    print(f"Logs, images and results: {work}")
    return 1 if counts["FAIL"] else (0 if counts["PASS"] else 2)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, OSError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        sys.exit(1)
