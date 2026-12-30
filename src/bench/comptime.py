"""Debug compile-time benchmarks. Run from the checkout after zig build."""
import argparse
import os
from pathlib import Path
import re
import statistics
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
SOURCE = (HERE / "nibbles.in").read_text()


def nibbles(size):
    message = "0123456789abcdef" * (size // 16)
    encoded = "".join(chr(97 + int(x, 16)) for x in message.encode().hex())
    return (SOURCE.replace("[16,byte]", f"[{size},byte]")
            .replace("[32,byte]", f"[{2*size},byte]")
            .replace("0123456789abcdef", message)
            .replace("dadbdcdddedfdgdhdidjgbgcgdgegfgg", encoded))


def run(compiler, path, backend, calls):
    args = [compiler, "--emit-c", "--profile", path]
    if backend == "ast":
        args.append("--comptime-ast")
    with tempfile.TemporaryFile() as log:
        with subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=log) as child:
            _, status, usage = os.wait4(child.pid, 0)
            child.returncode = os.waitstatus_to_exitcode(status)
        log.seek(0)
        text = log.read().decode()
    if child.returncode:
        raise SystemExit(text)
    total = float(re.search(r"compile: ([\d.]+) ms", text)[1])
    steps = int(re.search(r"evaluator: (\d+) steps", text)[1])
    rss = usage.ru_maxrss / (1024 if sys.platform != "darwin" else 1024**2)
    lower = codegen = prepare = execute = frame = 0
    if backend != "ast":
        used = re.search(r"comptime IR: (\d+) programs, (\d+) interpreted, "
                         r"([\d.]+) ms preparing, ([\d.]+) ms executing", text)
        if not used or int(used[2]) != calls:
            raise SystemExit("Requested backend fell back unexpectedly.\n" + text)
        prepare, execute = map(float, used.groups()[2:])
        frame = int(re.search(r"(\d+) bytes of frames", text)[1])
        lower, codegen = map(float, re.search(
            r"IR generation: ([\d.]+) ms lowering, ([\d.]+) ms", text).groups())
    return steps, total, prepare, lower, codegen, execute, frame, rss


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, default=HERE.parents[1] / "zig-out/bin/ccshl")
    parser.add_argument("--runs", type=int, default=3)
    options = parser.parse_args()
    if options.runs < 1:
        parser.error("runs must be positive")
    print("Medians in ms. Prepare includes lowering and code generation. Frame bytes and peak process RSS in MiB.")
    print(f"{'input':>9} {'mode':>4} {'steps':>9} {'total':>9} {'prepare':>9} "
          f"{'lower':>9} {'codegen':>9} {'execute':>9} {'frame':>9} {'RSS':>7}")
    with tempfile.TemporaryDirectory() as temp:
        path = Path(temp) / "bench.cshl"
        for size in [16, 256, 4096, 65536, None]:
            path.write_text(nibbles(size) if size else (HERE / "count.in").read_text())
            # The AST evaluator retains allocations per iteration. Bound its baseline.
            modes = ["ast"] if size and size <= 256 else []
            modes.append("ir")
            for mode in modes:
                samples = [run(options.compiler, path, mode, 2 if size else 1)
                           for _ in range(options.runs)]
                steps, *times, frame, rss = map(statistics.median, zip(*samples))
                print(f"{size or '1M loop':>9} {mode:>4} {steps:9.0f} " +
                      " ".join(f"{x:9.3f}" for x in times) + f" {frame:9.0f} {rss:7.1f}", flush=True)


if __name__ == "__main__":
    main()
