"""Unit tests for scripts/xcresult_junit.py.

  usage: python3 -m unittest discover -s scripts/tests
"""
import contextlib
import io
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import xcresult_junit  # noqa: E402


def results(*cases):
    """xcresulttool's test results for one bundle and suite holding `cases`."""
    return {
        "testNodes": [
            {
                "nodeType": "Unit test bundle",
                "name": "MarginTests",
                "children": [{"nodeType": "Test Suite", "name": "Bytes", "children": list(cases)}],
            }
        ]
    }


def case(name, result, *failures):
    return {
        "nodeType": "Test Case",
        "name": name,
        "result": result,
        "children": [{"nodeType": "Failure Message", "name": failure} for failure in failures],
    }


class XMLSafeTests(unittest.TestCase):
    def test_writes_characters_xml_does_not_allow_as_escapes(self):
        self.assertEqual(xcresult_junit.xml_safe("a\x00b\x07c\x1bd"), "a\\u0000b\\u0007c\\u001bd")
        self.assertEqual(xcresult_junit.xml_safe("\ud800￾￿"), "\\ud800\\ufffe\\uffff")

    def test_keeps_every_character_xml_allows(self):
        text = "tab\tline\ncarriage\r é 中文  � 😀 <&>"
        self.assertEqual(xcresult_junit.xml_safe(text), text)


class JUnitTests(unittest.TestCase):
    def test_a_control_character_in_a_failure_still_parses(self):
        failing = case("reads bytes\x01 (bytes())", "Failed", "XCTAssertEqual failed: (\"\x00\x07PNG\x1a\")")
        with contextlib.redirect_stderr(io.StringIO()):
            report, counts, _ = xcresult_junit.junit(results(failing))
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "tests.xml"
            ET.ElementTree(report).write(path, encoding="utf-8", xml_declaration=True)
            parsed = ET.parse(path).getroot()
        testcase = parsed.find("testsuite/testcase")
        self.assertEqual(testcase.get("name"), "reads bytes\\u0001 (bytes())")
        self.assertEqual(testcase.find("failure").text, 'XCTAssertEqual failed: ("\\u0000\\u0007PNG\\u001a")')
        self.assertEqual(counts, {"passed": 0, "skipped": 0, "failed": 1})


class SummaryLineTests(unittest.TestCase):
    def test_counts_a_retried_test_among_those_that_passed(self):
        counts = {"passed": 32, "skipped": 0, "failed": 1}
        line = xcresult_junit.summary_line(counts, [("MarginTests/Bytes", "flaky")])
        self.assertEqual(line, "32 passed (1 only on a retry), 0 skipped, 1 failed")

    def test_says_nothing_of_retries_when_none_passed_on_one(self):
        counts = {"passed": 3, "skipped": 1, "failed": 0}
        self.assertEqual(xcresult_junit.summary_line(counts, []), "3 passed, 1 skipped, 0 failed")


if __name__ == "__main__":
    unittest.main()
