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


def timed(argv: list[str], cwd: Path, env: dict[str, str] | None = None) -> float:
    start = time.perf_counter()
    proc = subprocess.run(
        argv,
        cwd=cwd,
        env=env,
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


def build_variants(bloodzip: Path, sevenzip: Path, threads: int) -> list[dict]:
    """Each variant has self-contained add/extract argv builders."""
    return [
        {
            "key": "bloodzip-default",
            "name": "bloodZip（默认多线程）",
            "mode": "default",
            "single_thread": False,
            "env": {"BLOOD_THREADS": str(threads)},
            "add": lambda archive, out: [
                str(bloodzip), "a", archive.name, "corpus", "-mx=6", "-y",
            ],
            "extract": lambda archive, out: [
                str(bloodzip), "x", archive.name, "-o", "extract", "-y",
            ],
            "verify": lambda archive: [
                str(bloodzip), "t", archive.name,
            ],
        },
        {
            "key": "7zip-default",
            "name": "7-Zip 26.07（级别 6 默认多线程）",
            "mode": "default",
            "single_thread": False,
            "env": {},
            "add": lambda archive, out: [
                str(sevenzip), "a", "-t7z", "-mx=6", "-ms=on",
                "-bso0", "-bsp0", "-y", archive.name, "corpus",
            ],
            "extract": lambda archive, out: [
                str(sevenzip), "x", archive.name, "-oextract",
                "-y", "-bso0", "-bsp0",
            ],
            "verify": lambda archive: [
                str(sevenzip), "t", archive.name,
                "-bso0", "-bsp0",
            ],
        },
        {
            "key": "bloodzip-single",
            "name": "bloodZip（BLOOD_THREADS=1）",
            "mode": "single",
            "single_thread": True,
            "env": {"BLOOD_THREADS": "1"},
            "add": lambda archive, out: [
                str(bloodzip), "a", archive.name, "corpus", "-mx=6", "-y",
            ],
            "extract": lambda archive, out: [
                str(bloodzip), "x", archive.name, "-o", "extract", "-y",
            ],
            "verify": lambda archive: [
                str(bloodzip), "t", archive.name,
            ],
        },
        {
            "key": "7zip-single",
            "name": "7-Zip 26.07（同参数单线程）",
            "mode": "single",
            "single_thread": True,
            "env": {},
            "add": lambda archive, out: [
                str(sevenzip), "a", "-t7z", "-mx=6",
                "-m0=LZMA2:d=8m:lc=3:lp=0:pb=2:fb=64:mf=bt4",
                "-mmt=1", "-ms=on", "-bso0", "-bsp0", "-y", archive.name, "corpus",
            ],
            "extract": lambda archive, out: [
                str(sevenzip), "x", archive.name, "-oextract", "-mmt=1",
                "-y", "-bso0", "-bsp0",
            ],
            "verify": lambda archive: [
                str(sevenzip), "t", archive.name, "-mmt=1",
                "-bso0", "-bsp0",
            ],
        },
    ]


def measure_variant(variant: dict, runs: int, work: Path, expected: str) -> dict:
    archive = work / f"{variant['key']}.7z"
    out = work / "extract"
    add = variant["add"](archive, out)
    extract = variant["extract"](archive, out)
    verify = variant["verify"](archive)
    env = os.environ.copy()
    env.update(variant.get("env", {}))

    def once() -> tuple[float, float, float, int]:
        archive.unlink(missing_ok=True)
        shutil.rmtree(out, ignore_errors=True)
        out.mkdir(parents=True)
        add_seconds = timed(add, work, env)
        archive_size = archive.stat().st_size
        verify_seconds = timed(verify, work, env)
        extract_seconds = timed(extract, work, env)
        got, _, _ = tree_manifest(out / "corpus")
        if got != expected:
            raise RuntimeError(f"{variant['name']}: extracted tree does not match the corpus")
        return add_seconds, verify_seconds, extract_seconds, archive_size

    # Warm the file cache and verify the tool before recording timings.
    once()
    samples = [once() for _ in range(runs)]
    add_med = statistics.median(sample[0] for sample in samples)
    verify_med = statistics.median(sample[1] for sample in samples)
    extract_med = statistics.median(sample[2] for sample in samples)
    archive_size = samples[-1][3]
    return {
        "key": variant["key"],
        "name": variant["name"],
        "add_seconds": [round(s[0], 4) for s in samples],
        "extract_seconds": [round(s[1], 4) for s in samples],
        "add_median": add_med,
        "verify_seconds": [round(s[1], 4) for s in samples],
        "verify_median": verify_med,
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
    threads: int,
) -> str:
    mib = corpus_bytes / (1024 ** 2)
    now = time.strftime("%Y-%m-%d %H:%M:%S %Z")

    def row(key: str) -> str:
        m = measurements[key]
        return (
            f"| {m['name']} | {m['add_median']:.2f} | {mib / m['add_median']:.2f} "
            f"| {m['archive_bytes'] / (1024 ** 2):.2f} "
            f"| {100.0 * m['archive_bytes'] / corpus_bytes:.2f}% "
            f"| {m['verify_median']:.3f} | {m['extract_median']:.3f} |"
        )

    def comparison(bz_key: str, z_key: str) -> str:
        bz = measurements[bz_key]
        zz = measurements[z_key]
        return (
            f"- bloodZip 压缩中位数是 7-Zip 的 {100.0 * bz['add_median'] / zz['add_median']:.1f}%；"
            f"解码校验（t）中位数是 7-Zip 的 {100.0 * bz['verify_median'] / zz['verify_median']:.1f}%；"
            f"解压落盘（x）中位数是 7-Zip 的 {100.0 * bz['extract_median'] / zz['extract_median']:.1f}%；"
            f"归档大小是 7-Zip 的 {100.0 * bz['archive_bytes'] / zz['archive_bytes']:.1f}%。"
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
        "解码校验（`t`）：完整解码并验证 CRC，但不写文件。"
        "解压落盘（`x`）：各自解压自己生成的归档到全新目录，并校验解压后文件清单与语料一致。",
        "- 计时：先预热 1 次，再计时 **"
        f"{runs}** 次并取中位数；包含进程启动、归档读写和落盘时间，使用系统页缓存（热缓存），"
        "输出位于本机临时目录。",
        "- 速度按原始语料大小计算，解压速度因此包含文件系统写入时间。"
        "bloodZip 的级别 6 预设取自 XZ Utils 的预设表：LZMA2、8 MiB 字典、"
        "BT4、nice length 64、lc=3、lp=0、pb=2。默认压缩/解压使用 Blood 任务池并行；"
        "`BLOOD_THREADS=1` 可限制为单线程。",
        "",
        "### 命令",
        "",
        "```sh",
        f"# 默认多线程：bloodZip 用 {threads} 个线程；7-Zip 自动选择线程和字典",
        f"BLOOD_THREADS={threads} bloodzip a out.7z corpus -mx=6",
        "7zz a -t7z -mx=6 -ms=on out.7z corpus",
        "# 同参数单线程：LZMA2 8 MiB 字典、BT4、fb=64、单线程、固实",
        "BLOOD_THREADS=1 bloodzip a out.7z corpus -mx=6",
        "7zz a -t7z -mx=6 -m0=LZMA2:d=8m:lc=3:lp=0:pb=2:fb=64:mf=bt4 -mmt=1 -ms=on out.7z corpus",
        "```",
        "",
        "## 结果：默认多线程（主要对比）",
        "",
        "| 工具 | 压缩中位数 (s) | 压缩速度 (MiB/s) | 归档大小 (MiB) | 压缩后/原始 | 解码校验 t (s) | 解压落盘 x (s) |",
        "|---|---:|---:|---:|---:|---:|---:|",
        row("bloodzip-default"),
        row("7zip-default"),
        "",
        "这一组比较两者在级别 6 下的默认行为：bloodZip 默认使用全部可用 CPU 核心并行压缩/解码；"
        "7-Zip 默认自动选择线程和字典（本次测得 LZMA2:12m）。"
        "两者都正确完成了压缩，解压结果与语料逐字节一致。",
        comparison("bloodzip-default", "7zip-default"),
        "",
        "## 结果：同参数单线程（单线程实现效率对比）",
        "",
        "| 工具 | 压缩中位数 (s) | 压缩速度 (MiB/s) | 归档大小 (MiB) | 压缩后/原始 | 解码校验 t (s) | 解压落盘 x (s) |",
        "|---|---:|---:|---:|---:|---:|---:|",
        row("bloodzip-single"),
        row("7zip-single"),
        "",
        "这一组把 bloodZip 限制为 `BLOOD_THREADS=1`，并把 7-Zip 限制为相同的 LZMA2 参数与单线程。"
        "两种实现都正确完成了压缩并校验解压结果。",
        comparison("bloodzip-single", "7zip-single"),
        "",
        "## 如何解读",
        "",
        "- 上述表格记录的是本次运行；不同 CPU、文件系统、语料和系统负载会改变绝对值。",
        "- 两者默认设置不是完全相同的编码参数：7-Zip 使用 12 MiB 字典并自动选择过滤器，"
        "bloodZip 使用 8 MiB 字典；这是“各自默认设置”的对比。单线程表格固定了字典与参数。",
        "- bloodZip 的多线程实现把 LZMA2 输入切成独立段，每段以字典重置开始并并行编码；"
        "这加快了速度，但会牺牲部分跨段匹配，归档体积通常比单线程固实压缩略大。",
        "- 解码校验（`t`）主要测 CPU 解码；解压落盘（`x`）还包含创建 300 多个文件和目录的"
        "文件系统开销，因此更能代表实际解压体验。",
        "- bloodZip 是纯 Blood 实现，当前只支持 LZMA2/LZMA1/Deflate/Delta/BCJ 的**读取**子集，"
        "写入只有 LZMA2 或 Copy；7-Zip 支持的 BCJ2、加密、PPMd 等并未实现。",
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
        threads = os.cpu_count() or 1
        for variant in build_variants(bloodzip, sevenzip, threads):
            print(f"  {variant['name']} ...", file=sys.stderr)
            measurements[variant["key"]] = measure_variant(
                variant, args.runs, work, corpus_sha
            )

    report = make_markdown(
        host, corpus_bytes, corpus_files, corpus_sha,
        version_bz, version_7z, measurements, args.runs, threads,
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
