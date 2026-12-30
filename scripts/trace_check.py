#!/usr/bin/env python3
"""Requirement trace check: specs versus tests that ran and passed.

Requirement IDs come from docs/specs/**/*.md (README.md files are skipped).
Test results come from JUnit XML in reports/junit/, which almost every test
runner can write, so the check works for any language. Reading results instead
of test source means skipped, failing, and commented-out tests never count.

  spec:  ### Requirement: LEDGER-2.1 Title
         ### Requirement: LEDGER-5.1 (manual) Title
         ### Requirement: LEDGER-6.1 (ui) Title
  test:  a passing test whose reported name contains LEDGER-2.1,
         or LEDGER_2_1 where test names must be identifiers

A (ui) requirement is one that only a UI test proves. CI runs those after the merge, not for a pull
request (docs/adr/0008-run-the-ui-tests-after-the-merge.md), so --ran says which tests the reports are of:

  all    every test, as scripts/check.sh runs them: each requirement needs a passing test
  no-ui  every test but the UI tests, as for a pull request: lists the (ui) ones, which need none here
  ui     the UI tests alone, as on main: only the (ui) ones need one

Exits 1 on any of:
  untested          a requirement no passing test cites
  not only (ui)     a (ui) requirement that a passing test other than a UI test cites: take the mark away
  unknown or stale  a passing test cites an ID no spec declares (a typo, or a
                    requirement whose version was bumped)
  duplicate         a requirement number declared more than once
  malformed         a heading that looks like a requirement (any level, any case,
                    singular or plural) but is not exactly "### Requirement: <ID>"
"""
import argparse
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

HEADING = re.compile(r"^ {0,3}#+\s*requirements?\b", re.IGNORECASE)  # anything that looks like one
SECTION = re.compile(r"^##\s+Requirements\s*$")  # the section heading in the spec format
REQUIREMENT = re.compile(r"^###\s+Requirement:\s+([A-Z][A-Z0-9]*-\d+\.\d+)(?:\s+\((manual|ui)\))?(?:\s|$)")
CITATION = re.compile(r"(?<![A-Za-z0-9])([A-Z][A-Z0-9]*)[-_](\d+)[._](\d+)(?![0-9])")
NOT_PASSED = {"skipped", "failure", "error"}
UI_TESTS = "MarginAcceptanceUITests"  # the test bundle whose tests alone can prove a (ui) requirement


def read_specs(root):
    declared, marked, malformed, numbers = set(), {"manual": set(), "ui": set()}, [], {}
    for path in sorted(root.rglob("*.md")):
        if path.name == "README.md":
            continue
        for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if not HEADING.match(line) or SECTION.match(line):
                continue
            match = REQUIREMENT.match(line)
            if not match:
                malformed.append(f"{path}:{lineno}: {line.strip()}")
                continue
            rid = match.group(1)
            declared.add(rid)
            numbers.setdefault(rid.rsplit(".", 1)[0], []).append(rid)
            if match.group(2):
                marked[match.group(2)].add(rid)
    duplicates = [f"{n}: {', '.join(ids)}" for n, ids in sorted(numbers.items()) if len(ids) > 1]
    return declared, marked["manual"], marked["ui"], duplicates, malformed


def read_passing_citations(root):
    """The IDs that passing UI tests cite, and those that other passing tests cite."""
    by_ui_tests, by_others = set(), set()
    for path in sorted(root.rglob("*.xml")):
        try:
            cases = list(ET.parse(path).getroot().iter("testcase"))
        except ET.ParseError as err:
            sys.exit(f"trace-check: cannot read {path}: {err}")
        for case in cases:
            if case.get("status") == "notrun" or case.get("result") == "suppressed":
                continue
            if any(child.tag in NOT_PASSED for child in case):
                continue
            name = f"{case.get('classname', '')} {case.get('name', '')}"
            cited = by_ui_tests if name.startswith(UI_TESTS + "/") else by_others
            cited.update(f"{d}-{n}.{v}" for d, n, v in CITATION.findall(name))
    return by_ui_tests, by_others


def trace(specs, reports, ran="all"):
    """Prints what the reports leave unproven, and returns whether that is nothing. `ran` is as for --ran."""
    declared, manual, ui, duplicates, malformed = read_specs(specs)
    by_ui_tests, by_others = read_passing_citations(reports)
    cited = by_ui_tests | by_others
    needed = {"all": declared - manual, "no-ui": declared - manual - ui, "ui": ui}[ran]
    problems = {
        "untested": sorted(needed - cited),
        "not only (ui)": sorted(ui & by_others),
        "unknown or stale": sorted(cited - declared),
        "duplicate": duplicates,
        "malformed": malformed,
    }
    if manual:
        print("manual (verify by hand before release):", *sorted(manual), sep="\n  ")
    if ran == "no-ui" and ui:
        print("ui (only a UI test proves them, which runs after the merge):", *sorted(ui), sep="\n  ")
    for label, items in problems.items():
        if items:
            print(f"{label}:", *items, sep="\n  ")
    return not any(problems.values())


def main():
    parser = argparse.ArgumentParser(description="Requirement trace check: specs versus passing tests.")
    parser.add_argument("--specs", type=Path, default=Path("docs/specs"))
    parser.add_argument("--reports", type=Path, default=Path("reports/junit"))
    parser.add_argument("--ran", choices=["all", "no-ui", "ui"], default="all")
    args = parser.parse_args()
    return 0 if trace(args.specs, args.reports, args.ran) else 1


if __name__ == "__main__":
    sys.exit(main())
