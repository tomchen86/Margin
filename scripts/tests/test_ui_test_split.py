"""Unit tests for scripts/ui_test_split.py, on the UI tests as they are.

  usage: python3 -m unittest discover -s scripts/tests
"""
import contextlib
import io
import re
import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import ui_test_split  # noqa: E402

WORKFLOW = Path(__file__).resolve().parent.parent.parent / ".github/workflows/ui.yml"


def every():
    return [f"{ui_test_split.TARGET}/{suite}/{test}" for suite, tests in ui_test_split.tests().items() for test in tests]


def part(number, parts):
    """The tests that xcodebuild runs with the arguments printed for this part."""
    out = io.StringIO()
    with mock.patch.object(sys, "argv", ["ui_test_split.py", str(number), str(parts)]):
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(io.StringIO()):
            ui_test_split.main()
    only, skipped = [], []
    for argument in out.getvalue().split():
        kind, test = argument.split(":")
        {"-only-testing": only, "-skip-testing": skipped}[kind].append(test)
    if only == [ui_test_split.TARGET]:
        return [test for test in every() if test not in skipped]
    assert not skipped
    return only


class SplitTests(unittest.TestCase):
    def test_the_jobs_run_every_ui_test_and_none_twice(self):
        jobs = [int(number) for number in re.search(r"part: \[([\d, ]+)\]", WORKFLOW.read_text()).group(1).split(",")]
        self.assertEqual(jobs, list(range(1, len(jobs) + 1)))
        ran = [test for job in jobs for test in part(job, len(jobs))]
        self.assertEqual(sorted(ran), sorted(set(every())))

    def test_finds_every_ui_test_there_is(self):
        named = [
            name
            for source in ui_test_split.FOLDER.rglob("*.swift")
            for name in re.findall(r"\bfunc\s+(test_\w+)\s*\(\s*\)", source.read_text(encoding="utf-8"))
        ]
        self.assertGreater(len(named), 0)
        self.assertEqual(sorted(named), sorted(test.rsplit("/", 1)[1] for test in every()))

    def test_the_parts_differ_by_one_test_at_most(self):
        lengths = [len(part(number, 4)) for number in range(1, 5)]
        self.assertLessEqual(max(lengths) - min(lengths), 1)


if __name__ == "__main__":
    unittest.main()
