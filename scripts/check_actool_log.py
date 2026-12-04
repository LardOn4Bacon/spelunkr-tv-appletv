#!/usr/bin/env python3
"""Fail if an xcodebuild log contains asset-catalog warnings.

tvOS treats an iOS-style app icon set as unassigned children. That used to
pass CI because xcodebuild does not fail the build for an actool warning.
"""
import re
import sys

PATTERN = re.compile(
    r"unassigned child"
    r"|actool: warning"
    r"|actool: error"
    r"|The app icon set"
    r"|\.xcassets: warning:"
    r"|brandassets: warning:"
    r"|imagestack: warning:",
    re.IGNORECASE,
)


def main():
    if len(sys.argv) != 2:
        print("usage: check_actool_log.py <xcodebuild-log>", file=sys.stderr)
        return 2
    path = sys.argv[1]
    with open(path, errors="replace") as handle:
        lines = handle.readlines()
    matches = [line.rstrip() for line in lines if PATTERN.search(line)]
    if not matches:
        print("No asset catalog warnings in %s" % path)
        return 0
    print("Asset catalog warnings are failures (%d):" % len(matches))
    for line in matches:
        print(line)
    return 1


if __name__ == "__main__":
    sys.exit(main())
