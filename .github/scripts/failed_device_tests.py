#!/usr/bin/env python3
"""Prints which Android device tests failed and why, from the results Gradle
wrote below the app's folder $1: Gradle itself says only that one failed and
names a report left on the runner. Used by emulator.yml and
android-versions.yml."""

import pathlib
import sys
import xml.etree.ElementTree as xml

results = pathlib.Path(sys.argv[1], 'build/app/outputs/androidTest-results')
for path in sorted(results.rglob('*.xml')):
    for case in xml.parse(path).iter('testcase'):
        for fault in [*case.findall('failure'), *case.findall('error')]:
            print(f"{case.get('classname')}.{case.get('name')}")
            print((fault.text or fault.get('message') or '')[:4000])
