#!/usr/bin/env python3
"""Split the UI tests into parts of about equal length, for CI's parallel UI test jobs.

  usage: python3 scripts/ui_test_split.py <part> <parts>    (part counts from 1)

Prints the xcodebuild arguments that run one part, one per line. The UI tests are dealt out
one test method at a time, in turn, suite by suite (sorted by name) and within a suite in the
order they are written. So every suite, a new one included, is spread over all the parts, and
the parts differ by at most one test, however the suites grow.

The last part runs the whole UI test target except the tests the other parts run. A test this
script does not find in the sources, such as one a helper adds, still runs there.
"""
import re
import sys
from pathlib import Path

TARGET = "MarginAcceptanceUITests"
FOLDER = Path(__file__).resolve().parent.parent / "tests/acceptance-ui"
# A type declared at the top level of a file, and an XCTest method inside it.
TYPE = re.compile(r"^(?:(?:final|public|internal|@\w+)\s+)*(class|extension)\s+(\w+)\s*(:\s*([\w.]+))?")
TEST = re.compile(r"^\s+(?:@\w+\s+)*func\s+(test\w*)\s*\(\s*\)")


def tests():
    """Returns {suite: [test method, ...]} for every XCTestCase subclass in the UI test folder."""
    cases, found = set(), {}
    for source in sorted(FOLDER.rglob("*.swift")):
        current = None
        for line in source.read_text(encoding="utf-8").splitlines():
            declared = TYPE.match(line)
            if declared:
                kind, current, _, superclass = declared.groups()
                if kind == "class" and superclass in ("XCTestCase", "XCTest.XCTestCase"):
                    cases.add(current)
                continue
            method = TEST.match(line)
            if method and current:
                found.setdefault(current, []).append(method.group(1))
    return {suite: found[suite] for suite in sorted(found) if suite in cases}


def main():
    if len(sys.argv) != 3 or not all(a.isdigit() for a in sys.argv[1:]):
        sys.exit("usage: ui_test_split.py <part> <parts>")
    part, parts = int(sys.argv[1]), int(sys.argv[2])
    if not 1 <= part <= parts:
        sys.exit(f"ui_test_split: part {part} is not one of 1 to {parts}")
    # Each name once: a method defined twice, as in both branches of an #if, would otherwise land
    # in two parts, and the last part, which skips the others' tests, would run it as well.
    every = list(dict.fromkeys(f"{TARGET}/{suite}/{test}" for suite, methods in tests().items() for test in methods))
    if not every:
        sys.exit(f"ui_test_split: found no UI tests in {FOLDER}")
    mine = every[part - 1 :: parts]
    if part < parts:
        print(*(f"-only-testing:{test}" for test in mine), sep="\n")
    else:
        others = [test for test in every if test not in mine]
        print(f"-only-testing:{TARGET}", *(f"-skip-testing:{test}" for test in others), sep="\n")
    print(f"ui_test_split: part {part} of {parts} runs {len(mine)} of the {len(every)} UI tests found", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
