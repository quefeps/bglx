"""Keep the shared error hierarchy boring and predictable."""

from __future__ import annotations

import unittest

from bglx.errors import AuditError, BglxError, DeviceError, PackError


class ErrorHierarchyTests(unittest.TestCase):
    def test_expected_errors_share_one_base(self):
        for error in (PackError, DeviceError, AuditError):
            self.assertTrue(issubclass(error, BglxError), error)
            self.assertTrue(issubclass(error, RuntimeError), error)

    def test_base_error_is_not_a_marker_only(self):
        with self.assertRaises(BglxError):
            raise PackError("bad archive")


if __name__ == "__main__":
    unittest.main()
