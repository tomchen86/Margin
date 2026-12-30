#!/usr/bin/env python3
"""Whether a CI run is green, from its test jobs' results and the JUnit reports they left.

  usage: python3 scripts/ci_gate.py check|ui <result of the test jobs>

`check` ends a pull request's run, which runs every test but the UI tests; `ui` ends the run of the UI tests, on main or
by hand (docs/adr/0008-run-the-ui-tests-after-the-merge.md). Each reads reports/junit/ and exits 1 unless

  - GitHub says that the test jobs succeeded: not failed, cancelled, timed out, or skipped;
  - every test that had to run is in the reports: for `check` some of each test bundle, for `ui` each UI test in the
    sources, whichever part ran it, so that a part that reported nothing shows;
  - no test in the reports failed;
  - for `check`, UI test names in the sources cite every (ui) requirement and no ID that the specs don't declare;
  - the requirement trace passes (scripts/trace_check.py, --ran no-ui or --ran ui).

It looks at the reports as well as at the jobs' result, so that a job that ran too little doesn't pass for a green one.
"""
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import trace_check
import ui_test_split

ROOT = Path(__file__).resolve().parent.parent
BUNDLES = ("MarginAcceptanceTests", "MarginTests")  # what a pull request's run has to report


def cases(reports):
    """Every (test bundle, suite/test, failed) in the reports."""
    for path in sorted(reports.rglob("*.xml")):
        for case in ET.parse(path).getroot().iter("testcase"):
            bundle, _, suite = case.get("classname", "").partition("/")
            failed = any(child.tag in ("failure", "error") for child in case)
            yield bundle, f"{suite}/{case.get('name', '')}", failed


def missing(kind, ran):
    """What had to run and isn't among `ran`, the (bundle, suite/test) in the reports."""
    if kind == "check":
        reported = {bundle for bundle, _ in ran}
        return [f"{bundle}: no test reported" for bundle in BUNDLES if bundle not in reported]
    tests = {test.split("(")[0] for bundle, test in ran if bundle == ui_test_split.TARGET}
    every = [f"{suite}/{test}" for suite, methods in ui_test_split.tests().items() for test in methods]
    return [f"{test}: not reported" for test in every if test not in tests] if every else ["no UI tests in the sources"]


def unproven(specs):
    """What the UI tests' names already show to be wrong with the (ui) requirements, though no UI test runs here."""
    declared, _, ui, _, _ = trace_check.read_specs(specs)
    names = " ".join(test for methods in ui_test_split.tests().values() for test in methods)
    cited = {f"{d}-{n}.{v}" for d, n, v in trace_check.CITATION.findall(names)}
    return [f"{rid}: marked (ui), and no UI test cites it" for rid in sorted(ui - cited)] + [
        f"{rid}: a UI test cites it, and no spec declares it" for rid in sorted(cited - declared)]


def green(kind, result, specs, reports):
    """Prints what keeps the run from being green, and returns whether that is nothing."""
    found = list(cases(reports))
    problems = [] if result == "success" else [f"the test jobs: {result or 'no result'}"]
    problems += missing(kind, {(bundle, test) for bundle, test, _ in found})
    problems += [f"{bundle}/{test}: failed" for bundle, test, failed in found if failed]
    if kind == "check":
        problems += unproven(specs)
    if problems:
        print("not green:", *problems, sep="\n  ")
    traced = trace_check.trace(specs, reports, "no-ui" if kind == "check" else "ui")
    print(f"{kind}: {len(found)} tests reported, test jobs: {result}")
    return traced and not problems


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in ("check", "ui"):
        sys.exit("usage: ci_gate.py check|ui <result of the test jobs>")
    return 0 if green(sys.argv[1], sys.argv[2], ROOT / "docs/specs", ROOT / "reports/junit") else 1


if __name__ == "__main__":
    sys.exit(main())
