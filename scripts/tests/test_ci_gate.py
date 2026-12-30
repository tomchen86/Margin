"""Unit tests for scripts/ci_gate.py and the requirement trace it ends with (scripts/trace_check.py).

  usage: python3 -m unittest discover -s scripts/tests
"""
import contextlib
import io
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import ci_gate  # noqa: E402
import trace_check  # noqa: E402

SPEC = """# Fruit

### Requirement: FRUIT-1.1 Ripens
### Requirement: FRUIT-2.1 (ui) Shows
### Requirement: FRUIT-3.1 (manual) Tastes
"""
HOSTED = ("MarginAcceptanceTests/Fruit", "[FRUIT-1.1] ripens (ripens())", None)
UNIT = ("MarginTests/Bytes", "reads bytes (bytes())", None)
SHOWS = ("MarginAcceptanceUITests/FruitUITests", "test_FRUIT_2_1_shows()", None)
OPENS = ("MarginAcceptanceUITests/FruitUITests", "test_opens()", None)
SOURCES = {"FruitUITests": ["test_FRUIT_2_1_shows", "test_opens"]}


def failed(test):
    return (*test[:2], "failure")


def skipped(test):
    return (*test[:2], "skipped")


class GateTests(unittest.TestCase):
    def gate(self, kind, *reports, result="success", spec=SPEC):
        """Whether the run is green, and what is printed, with `reports`, each the test cases of one job."""
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "specs/fruit").mkdir(parents=True)
            (root / "specs/fruit/spec.md").write_text(spec, encoding="utf-8")
            for number, cases in enumerate(reports, 1):
                suite = ET.Element("testsuite")
                for classname, name, outcome in cases:
                    case = ET.SubElement(suite, "testcase", classname=classname, name=name)
                    if outcome:
                        ET.SubElement(case, outcome)
                path = root / f"reports/junit-{number}/tests.xml"
                path.parent.mkdir(parents=True)
                ET.ElementTree(suite).write(path)
            out = io.StringIO()
            with contextlib.redirect_stdout(out), mock.patch.object(ci_gate.ui_test_split, "tests", lambda: SOURCES):
                green = ci_gate.green(kind, result, root / "specs", root / "reports")
        return green, out.getvalue()

    def assert_red(self, saying, kind, *reports, **options):
        green, out = self.gate(kind, *reports, **options)
        self.assertFalse(green, out)
        self.assertIn(saying, out)


class CheckTests(GateTests):
    def test_is_green_without_the_ui_tests_and_lists_what_only_they_prove(self):
        green, out = self.gate("check", [HOSTED, UNIT])
        self.assertTrue(green, out)
        self.assertIn("ui (only a UI test proves them, which runs after the merge):\n  FRUIT-2.1", out)

    def test_is_red_when_the_job_did_not_succeed(self):
        for result in ["failure", "cancelled", "skipped", ""]:
            self.assert_red("the test jobs:", "check", [HOSTED, UNIT], result=result)

    def test_is_red_when_a_test_failed_though_the_job_says_success(self):
        self.assert_red("ripens (ripens()): failed", "check", [failed(HOSTED), UNIT])
        self.assert_red("reads bytes (bytes()): failed", "check", [HOSTED, failed(UNIT)])

    def test_is_red_when_the_unit_or_the_hosted_tests_are_missing(self):
        self.assert_red("MarginTests: no test reported", "check", [HOSTED])
        self.assert_red("MarginAcceptanceTests: no test reported", "check", [UNIT])
        self.assert_red("MarginTests: no test reported", "check")

    def test_is_red_when_a_requirement_is_untraced(self):
        other = ("MarginAcceptanceTests/Fruit", "grows (grows())", None)
        self.assert_red("untested:\n  FRUIT-1.1", "check", [other, UNIT])
        self.assert_red("untested:\n  FRUIT-1.1", "check", [skipped(HOSTED), other, UNIT])

    def test_is_red_when_a_requirement_only_a_ui_test_proves_has_no_mark(self):
        self.assert_red("untested:\n  FRUIT-2.1", "check", [HOSTED, UNIT], spec=SPEC.replace("(ui) ", ""))

    def test_is_red_when_no_ui_test_cites_a_marked_requirement(self):
        spec = SPEC + "### Requirement: FRUIT-4.1 (ui) Grows\n"
        self.assert_red("FRUIT-4.1: marked (ui), and no UI test cites it", "check", [HOSTED, UNIT], spec=spec)

    def test_is_red_when_a_ui_test_cites_an_unknown_requirement(self):
        with mock.patch.dict(SOURCES, {"TreeUITests": ["test_FRUIT_4_1_grows"]}):
            self.assert_red("FRUIT-4.1: a UI test cites it, and no spec declares it", "check", [HOSTED, UNIT])

    def test_is_red_when_a_marked_requirement_has_another_test(self):
        hosted = ("MarginAcceptanceTests/Fruit", "[FRUIT-2.1] shows (shows())", None)
        self.assert_red("not only (ui):\n  FRUIT-2.1", "check", [HOSTED, hosted, UNIT])

    def test_is_red_when_a_test_cites_an_unknown_requirement(self):
        stale = ("MarginAcceptanceTests/Fruit", "[FRUIT-1.0] ripened (ripened())", None)
        self.assert_red("unknown or stale:\n  FRUIT-1.0", "check", [HOSTED, stale, UNIT])


class UITests(GateTests):
    def test_is_green_with_every_ui_test_whichever_part_ran_it(self):
        green, out = self.gate("ui", [SHOWS], [OPENS])
        self.assertTrue(green, out)

    def test_is_red_when_a_part_did_not_succeed(self):
        self.assert_red("the test jobs: failure", "ui", [SHOWS], [OPENS], result="failure")

    def test_is_red_when_a_ui_test_failed(self):
        self.assert_red("test_opens(): failed", "ui", [SHOWS], [failed(OPENS)])

    def test_is_red_when_a_part_reports_nothing(self):
        self.assert_red("FruitUITests/test_opens: not reported", "ui", [SHOWS])
        self.assert_red("FruitUITests/test_opens: not reported", "ui", [SHOWS], [])
        self.assert_red("FruitUITests/test_opens: not reported", "ui")

    def test_is_red_when_a_marked_requirement_has_no_passing_test(self):
        self.assert_red("untested:\n  FRUIT-2.1", "ui", [skipped(SHOWS)], [OPENS])

    def test_leaves_the_other_requirements_to_check(self):
        _, out = self.gate("ui", [SHOWS], [OPENS])
        self.assertNotIn("FRUIT-1.1", out)


class TraceTests(unittest.TestCase):
    def test_needs_a_test_for_every_requirement_when_every_test_ran(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "spec.md").write_text(SPEC, encoding="utf-8")
            (root / "tests.xml").write_text(
                f'<testsuite><testcase classname="{HOSTED[0]}" name="{HOSTED[1]}"/></testsuite>', encoding="utf-8")
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                self.assertFalse(trace_check.trace(root, root))
        self.assertIn("untested:\n  FRUIT-2.1", out.getvalue())


if __name__ == "__main__":
    unittest.main()
