#!/usr/bin/env python3
"""Turn the test results in an Xcode result bundle into JUnit XML for scripts/trace_check.py.

  usage: python3 scripts/xcresult_junit.py <result bundle> <JUnit XML file>

Reads `xcrun xcresulttool get test-results tests`. Each Swift Testing or XCTest test case
becomes one <testcase>: classname is the test bundle and its suites, name is the test's
display name, followed by its function name when that differs, so an ID in either is seen:

  @Test("[MARKDOWN-1.1] renders headings") func headings()
    -> name="[MARKDOWN-1.1] renders headings (headings())"

Only "Passed" counts as passed. "Skipped" and "Expected Failure" (a test inside
withKnownIssue) become <skipped>, anything else <failure>, so neither cites a requirement.
With xcodebuild's -retry-tests-on-failure, a test case is "Passed" when any of its runs
passed, and fails only when every run failed. A test case that passed only on a later run is
listed as PASSED ON RETRY, with why its earlier run failed, and in the GitHub Actions job
summary when GITHUB_STEP_SUMMARY is set, so a flaky test does not look like a clean pass.
A bundle with no test results, such as one from a failed build, writes no file.

A character XML 1.0 does not allow, such as a control character a failure message printed from
a file's bytes, is written as the text \\uXXXX, so the report still parses.
"""
import json
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

SKIPPED = {"Skipped", "Expected Failure"}
GROUPS = {"Unit test bundle", "UI test bundle", "Test Suite"}
# Every character outside XML 1.0's Char production: C0 controls but tab, newline and carriage
# return; lone surrogates; U+FFFE and U+FFFF.
NOT_XML = re.compile("[^\t\n\r\u0020-\ud7ff\ue000-\ufffd\U00010000-\U0010ffff]")


def xml_safe(text):
    """`text` with each character XML 1.0 does not allow written as \\uXXXX."""
    return NOT_XML.sub(lambda match: f"\\u{ord(match.group()):04x}", text)


def last_component(identifier):
    return identifier.rstrip("/").rsplit("/", 1)[-1] if identifier else ""


def label(node):
    name = node.get("name", "")
    identifier = last_component(node.get("nodeIdentifier") or node.get("nodeIdentifierURL", ""))
    return name if not identifier or identifier == name else f"{name} ({identifier})"


def messages(node):
    for child in node.get("children", []):
        if child.get("nodeType") == "Failure Message":
            yield child.get("name", "")
        yield from messages(child)


def failed_runs(node):
    """Yields every run of a test case that did not pass, as xcodebuild's retries record it."""
    for child in node.get("children", []):
        if child.get("nodeType") == "Repetition" and child.get("result") not in ("Passed", *SKIPPED):
            yield child
        else:
            yield from failed_runs(child)


def cases(node, path):
    """Yields (bundle, classname, name, node) for every test case below node."""
    kind = node.get("nodeType")
    if kind == "Test Case":
        yield path[0] if path else "", "/".join(path), label(node), node
        return
    if kind in GROUPS:
        path = path + [label(node)]
    # Any other node (the test plan, a device, a configuration, a kind added later) is looked through.
    for child in node.get("children", []):
        yield from cases(child, path)


def junit(results):
    """The JUnit report for `results`, xcresulttool's test results, with the counts of passed,
    skipped and failed test cases and the (classname, name) of each that passed only on a retry."""
    suites, counts, retried = {}, {"passed": 0, "skipped": 0, "failed": 0}, []
    for root in results.get("testNodes", []):
        for bundle_name, classname, name, node in cases(root, []):
            bundle_name, classname, name = xml_safe(bundle_name), xml_safe(classname), xml_safe(name)
            suite = suites.setdefault(bundle_name, ET.Element("testsuite", name=bundle_name))
            case = ET.SubElement(suite, "testcase", classname=classname, name=name)
            if "durationInSeconds" in node:
                case.set("time", f"{node['durationInSeconds']:.3f}")
            result = node.get("result", "")
            if result == "Passed":
                counts["passed"] += 1
                failed = list(failed_runs(node))
                if failed:
                    retried.append((classname, name))
                    why = [line for run in failed for line in [run.get("name", ""), *messages(run)]]
                    print(f"PASSED ON RETRY {classname} {name}", *map(xml_safe, why), sep="\n    ", file=sys.stderr)
                continue
            text = xml_safe("\n".join(messages(node)))
            if result in SKIPPED:
                counts["skipped"] += 1
                ET.SubElement(case, "skipped", message=xml_safe(result))
            else:
                counts["failed"] += 1
                ET.SubElement(case, "failure", message=xml_safe(result) or "unknown result").text = text
                # xcodebuild -quiet lists only failing identifiers; say what failed and why.
                print(f"FAILED {classname} {name}", *text.splitlines(), sep="\n    ", file=sys.stderr)

    report = ET.Element("testsuites")
    for suite in suites.values():
        testcases = suite.findall("testcase")
        suite.set("tests", str(len(testcases)))
        suite.set("failures", str(sum(1 for c in testcases if c.find("failure") is not None)))
        suite.set("skipped", str(sum(1 for c in testcases if c.find("skipped") is not None)))
        report.append(suite)
    return report, counts, retried


def summary_line(counts, retried):
    """How many passed, how many of those only on a retry, how many were skipped and failed."""
    passed = f"{counts['passed']} passed"
    if retried:
        passed += f" ({len(retried)} only on a retry)"
    return f"{passed}, {counts['skipped']} skipped, {counts['failed']} failed"


def main():
    if len(sys.argv) != 3:
        sys.exit("usage: xcresult_junit.py <result bundle> <JUnit XML file>")
    bundle, out = Path(sys.argv[1]), Path(sys.argv[2])
    if not bundle.exists():
        print(f"xcresult_junit: no result bundle at {bundle}: no test results to report", file=sys.stderr)
        return 0
    run = subprocess.run(
        ["xcrun", "xcresulttool", "get", "test-results", "tests", "--path", str(bundle)],
        capture_output=True,
        text=True,
    )
    if run.returncode != 0:
        print(f"xcresult_junit: {bundle} has no test results: {run.stderr.strip()}", file=sys.stderr)
        return 0
    report, counts, retried = junit(json.loads(run.stdout))
    out.parent.mkdir(parents=True, exist_ok=True)
    ET.ElementTree(report).write(out, encoding="utf-8", xml_declaration=True)
    print(f"xcresult_junit: {summary_line(counts, retried)}; written to {out}")
    write_job_summary(retried)
    return 0


def write_job_summary(retried):
    """Lists the tests that passed only on a retry in the GitHub Actions job summary, if any."""
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    if not path or not retried:
        return
    with open(path, "a", encoding="utf-8") as summary:
        summary.write(f"### Passed only on a retry ({len(retried)})\n\n")
        summary.write("Each failed its first run. A test that fails like this in Margin's own code is flaky.\n\n")
        summary.writelines(f"- `{classname}` {name}\n" for classname, name in retried)
        summary.write("\n")


if __name__ == "__main__":
    sys.exit(main())
