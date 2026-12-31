"""Cheap source checks for bugs that compile fine but show literal formatters or untranslated UI."""
from __future__ import annotations

import glob
import json
import os
import re
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SWIFT = sorted(glob.glob(os.path.join(ROOT, "app", "Sources", "*.swift"))
               + glob.glob(os.path.join(ROOT, "app", "Shared", "*.swift")))


class SwiftSourceHygieneTests(unittest.TestCase):
    def test_no_double_escaped_swift_interpolation(self):
        bad = chr(92) * 2 + "("
        for path in SWIFT:
            with open(path, encoding="utf-8") as fh:
                text = fh.read()
            self.assertNotIn(bad, text, f"double-escaped interpolation in {os.path.relpath(path, ROOT)}")

    def test_l10n_keys_exist_with_french(self):
        with open(os.path.join(ROOT, "app", "Resources", "Localizable.xcstrings"), encoding="utf-8") as fh:
            catalog = json.load(fh)
        strings = catalog["strings"]
        missing = []
        for path in SWIFT:
            with open(path, encoding="utf-8") as fh:
                text = fh.read()
            for key in re.findall(r'L10n\.tr\("((?:[^"\\]|\\.)*)"', text):
                key = key.replace("\\n", "\n")
                entry = strings.get(key)
                if not entry or "fr" not in entry.get("localizations", {}):
                    missing.append((os.path.relpath(path, ROOT), key[:70]))
        self.assertEqual(missing, [], f"missing/French-less L10n keys: {missing}")


if __name__ == "__main__":
    unittest.main()
