#!/usr/bin/env python3
"""Reproducible level-6 7z benchmark: bloodZip vs. the official 7-Zip CLI.

The corpus combines this repository's Blood sources and Markdown docs with
deterministic generated binary data. Both tools compress/extract their own
archives; all extraction results are verified against the original tree.

Run from any directory:
    python3 scripts/benchmark.py --runs 3 --output docs/benchmark.md
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import random
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
SEED = 20270101
RANDOM_BYTES = 2 * 1024 * 1024
PATTERN_BYTES = 2 * 1024 * 1024


def run_text(argv: list[str]) -> str:
    proc = subprocess.run(argv, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"command failed ({proc.returncode}): {' '.join(argv)}\n{proc.stdout}")
    return proc.stdout


def timed(argv: list[str], cwd: Path) -> float:
    start = time.perf_counter()
    proc = subprocess.run(
        argv,
        cwd=cwd,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
        text=True,
    )
    elapsed = time.perf_counter() - start
    if proc.returncode != 0:
        raise RuntimeError(
            f"command failed ({proc.returncode}): {' '.join(argv)}\n{proc.stderr}"
        )
    return elapsed


def tree_manifest(root: Path) -> tuple[str, int, int]:
    """Hash relative paths, sizes and contents; return (digest, files, bytes)."""
    digest = hashlib.sha256()
    files = 0
    total = 0
    for path in sorted(root.rglob("*"), key=lambda p: p.relative_to(root).as_posix()):
        if not path.is_file() or path.is_symlink():
            continue
        rel = path.relative_to(root).as_posix().encode("utf-8")
        data = path.read_bytes()
        digest.update(len(rel).to_bytes(8, "little"))
        digest.update(rel)
        digest.update(len(data).to_bytes(8, "little"))
        digest.update(hashlib.sha256(data).digest())
        files += 1
        total += len(data)
    return digest.hexdigest(), files, total


def build_corpus(root: Path) -> None:
    root.mkdir(parents=True)
    (root / "docs").mkdir()
    for doc in sorted((REPO / "docs").glob("*.md")):
        # Exclude the generated benchmark report so rewriting results cannot perturb
        # the corpus used to produce those results.
        if doc.name == "benchmark.md":
            continue
        shutil.copy2(doc, root / "docs" / doc.name)
    shutil.copytree(
        REPO / "bloodzip",
        root / "bloodzip",
        ignore=shutil.ignore_patterns(".DS_Store", "__pycache__", "*.pyc", ".git"),
    )
    generated = root / "generated"
    generated.mkdir()
    rng = random.Random(SEED)
    (generated / "random-2m.bin").write_bytes(rng.randbytes(RANDOM_BYTES))
    block = rng.randbytes(4096)
    (generated / "pattern-2m.bin").write_bytes(block * (PATTERN_BYTES // len(block)))


def host_description() -> dict[str, str]:
    info = {
        "os": platform.platform(),
        "machine": platform.machine(),
        "cpu_count": str(os.cpu_count() or "unknown"),
        "cpu": platform.processor() or "unknown",
        "memory": "unknown",
    }
    if sys.platform == "darwin":
        def sysctl(name: str) -> str:
            try:
                return run_text(["sysctl", "-n", name]).strip()
            except RuntimeError:
                return "unknown"

        info["cpu"] = sysctl("machdep.cpu.brand_string")
        info["model"] = sysctl("hw.model")
        info["os"] = f"macOS {run_text(['sw_vers', '-productVersion']).strip()} ({info['model']})"
        try:
            mem = int(sysctl("hw.memsize"))
            info["memory"] = f"{mem / (1024 ** 3):.0f} GiB"
        except (RuntimeError, ValueError):
            pass
    elif sys.platform.startswith("linux"):
        try:
            cpuinfo = Path("/proc/cpuinfo").read_text()
            for line in cpuinfo.splitlines():
                if line.startswith("model name"):
                    info["cpu"] = line.split(":", 1)[1].strip()
                    break
            mem_kib = next(
                int(line.split()[1])
                for line in Path("/proc/meminfo").read_text().splitlines()
                if line.startswith("MemTotal:")
            )
            info["memory"] = f"{mem_kib / (1024 ** 2):.1f} GiB"
        except (OSError, StopIteration, ValueError, IndexError):
            pass
        try:
            info["os"] = f"{run_text(['uname', '-sr']).strip()} ({platform.platform()})"
        except RuntimeError:
            pass
    return info


def first_line(text: str, needle: str | None = None) -> str:
    for line in text.splitlines():
        if line.strip() and (needle is None or needle in line):
            return line.strip()
    return text.strip().splitlines()[0] if text.strip() else "unknown"


def build_variants(bloodzip: Path, sevenzip: Path) -> list[dict]:
    """Each variant has self-contained add/extract argv builders."""
    return [
        {
            "key": "bloodzip",
            "name": "bloodZip 0.1.0",
            "mode": "single",
            "single_thread": True,
            "add": lambda archive, out: [
                str(bloodzip), "a", archive.name, "corpus", "-mx=6", "-y",
            ],
            "extract": lambda archive, out: [
                str(bloodzip), "x", archive.name, "-o", "extract", "-y",
            ],
        },
        {
            "key": "7zip-single",
            "name": "7-Zip 26.07（同参数单线程）",
            "mode": "single",
            "single_thread": True,
            "add": lambda archive, out: [
                str(sevenzip), "a", "-t7z", "-mx=6",
                "-m0=LZMA2:d=8m:lc=3:lp=0:pb=2:fb=64:mf=bt4",
                "-mmt=1", "-ms=on", "-bso0", "-bsp0", "-y", archive.name, "corpus",
            ],
            "extract": lambda archive, out: [
                str(sevenzip), "x", archive.name, "-oextract", "-mmt=1",
                "-y", "-bso0", "-bsp0",
            ],
        },
        {
            "key": "7zip-default",
            "name": "7-Zip 26.07（级别 6 默认设置）",
            "mode": "default",
            "single_thread": False,
            "add": lambda archive, out: [
                str(sevenzip), "a", "-t7z", "-mx=6", "-ms=on",
                "-bso0", "-bsp0", "-y", archive.name, "corpus",
            ],
            "extract": lambda archive, out: [
                str(sevenzip), "x", archive.name, "-oextract",
                "-y", "-bso0", "-bsp0",
            ],
        },
    ]


def measure_variant(variant: dict, runs: int, work: Path, expected: str) -> dict:
    archive = work / f"{variant['key']}.7z"
    out = work / "extract"
    add = variant["add"](archive, out)
    extract = variant["extract"](archive, out)

    def once() -> tuple[float, float, int]:
        archive.unlink(missing_ok=True)
        shutil.rmtree(out, ignore_errors=True)
        out.mkdir(parents=True)
        add_seconds = timed(add, work)
        archive_size = archive.stat().st_size
        extract_seconds = timed(extract, work)
        got, _, _ = tree_manifest(out / "corpus")
        if got != expected:
            raise RuntimeError(f"{variant['name']}: extracted tree does not match the corpus")
        return add_seconds, extract_seconds, archive_size

    # Warm the file cache and verify the tool before recording timings.
    once()
    samples = [once() for _ in range(runs)]
    add_med = statistics.median(sample[0] for sample in samples)
    extract_med = statistics.median(sample[1] for sample in samples)
    archive_size = samples[-1][2]
    return {
        "key": variant["key"],
        "name": variant["name"],
        "add_seconds": [round(s[0], 4) for s in samples],
        "extract_seconds": [round(s[1], 4) for s in samples],
        "add_median": add_med,
        "extract_median": extract_med,
        "archive_bytes": archive_size,
    }


def make_markdown(
    host: dict[str, str],
    corpus_bytes: int,
    corpus_files: int,
    corpus_sha: str,
    version_bz: str,
    version_7z: str,
    measurements: dict[str, dict],
    runs: int,
) -> str:
    mib = corpus_bytes / (1024 ** 2)
    now = time.strftime("%Y-%m-%d %H:%M:%S %Z")

    def row(key: str) -> str:
        m = measurements[key]
        return (
            f"| {m['name']} | {m['add_median']:.2f} | {mib / m['add_median']:.2f} "
            f"| {m['archive_bytes'] / (1024 ** 2):.2f} "
            f"| {100.0 * m['archive_bytes'] / corpus_bytes:.2f}% "
            f"| {m['extract_median']:.3f} | {mib / m['extract_median']:.1f} |"
        )

    lines = [
        "# bloodZip 与 7-Zip 性能实测",
        "",
        f"生成时间：{now}（本机时钟）",
        "",
        "> 本文数据由 [`scripts/benchmark.py`](../scripts/benchmark.py) 生成。"
        "这是单机、单一语料的实测结果，不代表所有文件类型、硬件或压缩级别。",
        "",
        "## 测试环境",
        "",
        "| 项目 | 值 |",
        "|---|---|",
        f"| 机器 | {host.get('model', 'unknown')}，{host['cpu']}，{host['cpu_count']} 逻辑核心，{host['memory']} |",
        f"| 系统 | {host['os']} |",
        f"| bloodZip | `{version_bz}` |",
        f"| 7-Zip | `{version_7z}`（官方 arm64 命令行 `7zz`，仅作测试对照） |",
        "",
        "## 测试语料与方法",
        "",
        f"- 语料：`docs/*.md`（不含本文 `benchmark.md`）、`bloodzip/` 源码，以及确定性生成的两份 2 MiB 二进制文件"
        f"（一份不可压缩随机数据、一份 4 KiB 重复块）。共 **{corpus_files} 个文件、"
        f"{corpus_bytes:,} 字节（{mib:.2f} MiB）**。",
        f"- 语料内容清单摘要（SHA-256）：`{corpus_sha}`（排序后的相对路径、长度与内容哈希）。",
        "- 压缩：级别 6、7z 格式、固实归档，输入为同一目录。"
        "解压：各自解压自己生成的归档到全新目录，并校验解压后文件清单与语料一致。",
        "- 计时：先预热 1 次，再计时 **"
        f"{runs}** 次并取中位数；包含进程启动、归档读写和落盘时间，使用系统页缓存（热缓存），"
        "输出位于本机临时目录。",
        "- 速度按原始语料大小计算，解压速度因此包含文件系统写入时间。"
        "bloodZip 的级别 6 预设取自 XZ Utils 的预设表：LZMA2、8 MiB 字典、"
        "BT4、nice length 64、lc=3、lp=0、pb=2。",
        "",
        "### 命令",
        "",
        "```sh",
        "# 同参数单线程：LZMA2 8 MiB 字典、BT4、fb=64、单线程、固实",
        "bloodzip a out.7z corpus -mx=6",
        "7zz a -t7z -mx=6 -m0=LZMA2:d=8m:lc=3:lp=0:pb=2:fb=64:mf=bt4 -mmt=1 -ms=on out.7z corpus",
        "# 7-Zip 级别 6 默认设置：自动线程、自动字典（本次测得 LZMA2:12m）",
        "7zz a -t7z -mx=6 -ms=on out.7z corpus",
        "```",
        "",
        "## 结果：同参数单线程（实现效率对比）",
        "",
        "| 工具 | 压缩中位数 (s) | 压缩速度 (MiB/s) | 归档大小 (MiB) | 压缩后/原始 | 解压中位数 (s) | 解压速度 (MiB/s) |",
        "|---|---:|---:|---:|---:|---:|---:|",
        row("bloodzip"),
        row("7zip-single"),
        "",
        "这一组把 7-Zip 限制为与 bloodZip 相同的 LZMA2 参数与单线程。"
        "两种实现都正确完成了压缩并校验解压结果。",
        "",
        "## 结果：级别 6 默认设置（开箱体验对比）",
        "",
        "| 工具 | 压缩中位数 (s) | 压缩速度 (MiB/s) | 归档大小 (MiB) | 压缩后/原始 | 解压中位数 (s) | 解压速度 (MiB/s) |",
        "|---|---:|---:|---:|---:|---:|---:|",
        row("bloodzip"),
        row("7zip-default"),
        "",
        "这里 7-Zip 使用官方默认的多线程与字典选择；bloodZip 当前是单线程 8 MiB 字典，"
        "因此这一组不是同参数比较。默认 7-Zip 的归档大小与具体版本的线程/字典策略有关。",
        "",
        "## 如何解读",
        "",
        "- 上述表格记录的是本次运行；不同 CPU、文件系统、语料和系统负载会改变绝对值。",
        "- bloodZip 是纯 Blood 实现，当前只支持 LZMA2/LZMA1/Deflate/Delta/BCJ 的**读取**子集，"
        "写入只有 LZMA2 或 Copy；7-Zip 支持的多线程、BCJ2、加密、PPMd 等并未实现。",
        "- 此项对比只覆盖 7z 压缩/解压吞吐与体积，不涵盖 GUI、压缩包格式覆盖面、"
        "功能完整性或长期维护成熟度。",
        "",
    ]
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bloodzip", type=Path, default=REPO / "dist/bloodzip-macos-arm64")
    parser.add_argument("--7zz", dest="sevenzip", type=Path, default=REPO / "vendor/7zip-bin/7zz")
    parser.add_argument("--runs", type=int, default=3)
    parser.add_argument("--output", type=Path, help="write Markdown results here")
    parser.add_argument("--json", type=Path, help="write raw measurements here")
    args = parser.parse_args()

    if args.runs < 1:
        parser.error("--runs must be at least 1")
    bloodzip = args.bloodzip.resolve()
    sevenzip = args.sevenzip.resolve()
    for label, path in (("bloodZip", bloodzip), ("7-Zip", sevenzip)):
        if not path.is_file() or not os.access(path, os.X_OK):
            parser.error(f"{label} executable not found: {path}")

    version_bz = first_line(run_text([str(bloodzip), "--version"]))
    version_7z = first_line(run_text([str(sevenzip), "i"]), "7-Zip")
    host = host_description()

    with tempfile.TemporaryDirectory(prefix="bloodzip-bench-") as tmp_name:
        tmp = Path(tmp_name)
        corpus = tmp / "corpus"
        build_corpus(corpus)
        corpus_sha, corpus_files, corpus_bytes = tree_manifest(corpus)
        print(
            f"corpus: {corpus_files} files, {corpus_bytes:,} bytes; "
            f"measuring {args.runs} timed run(s) after 1 warm-up",
            file=sys.stderr,
        )
        # Archives, the extraction directory and the corpus all live under the temp
        # directory so the relative "corpus" operand resolves for both tools.
        work = tmp
        measurements = {}
        for variant in build_variants(bloodzip, sevenzip):
            print(f"  {variant['name']} ...", file=sys.stderr)
            measurements[variant["key"]] = measure_variant(
                variant, args.runs, work, corpus_sha
            )

    report = make_markdown(
        host, corpus_bytes, corpus_files, corpus_sha,
        version_bz, version_7z, measurements, args.runs,
    )
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(report, encoding="utf-8")
    if args.json:
        args.json.parent.mkdir(parents=True, exist_ok=True)
        args.json.write_text(
            json.dumps(
                {
                    "host": host,
                    "corpus": {
                        "sha256": corpus_sha,
                        "files": corpus_files,
                        "bytes": corpus_bytes,
                    },
                    "versions": {"bloodzip": version_bz, "7zip": version_7z},
                    "runs": args.runs,
                    "measurements": measurements,
                },
                indent=2,
                ensure_ascii=False,
            ) + "\n",
            encoding="utf-8",
        )
    print(report)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
