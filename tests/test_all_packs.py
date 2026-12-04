"""Compatibility audit over the local 31-pack engine2 corpus.

The corpus lives in the sibling workspace. The fast test reads every zip and
classifies it. Set BGLX_ALL_PACKS=1 to also inject and verify a temporary copy
of every package.
"""

from __future__ import annotations

import os
import unittest
from pathlib import Path

from bglx.audit import audit_directory

REPO = Path(__file__).resolve().parents[1]
PACKS = REPO.parent / "engine2-packs-work" / "zips"


@unittest.skipUnless(PACKS.exists(), f"engine2 pack corpus not found: {PACKS}")
class AllPacksTests(unittest.TestCase):
    def test_audit_all_packs(self) -> None:
        rows = audit_directory(PACKS)
        self.assertEqual(len(rows), 31)
        games = {row["game"] for row in rows}
        self.assertIn("g2033", games)
        self.assertIn("g2041", games)
        self.assertIn("g20151434", games)
        for row in rows:
            self.assertTrue(row["engine2"], row["game"])
            self.assertNotEqual(row["archetype"], "unknown", row["game"])

    @unittest.skipUnless(os.environ.get("BGLX_ALL_PACKS") == "1", "set BGLX_ALL_PACKS=1")
    def test_inject_all_packs(self) -> None:
        rows = audit_directory(PACKS, inject_check=True)
        self.assertEqual(len(rows), 31)
        failures = [
            (row["game"], row.get("inject", {}).get("errors", []))
            for row in rows
            if not row.get("inject", {}).get("ok")
        ]
        self.assertEqual(failures, [])


if __name__ == "__main__":
    unittest.main()
