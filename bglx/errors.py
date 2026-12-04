"""Shared exception hierarchy for bglx.

Every error that is expected to reach the CLI should inherit from
:class:`BglxError`. That keeps the command line simple: it can catch one base
class and print a useful message instead of maintaining a list of unrelated
exception types.

Library code may still raise built-in exceptions for programmer mistakes
(``ValueError``, ``KeyError``), but expected user-facing failures should use
these classes.
"""

from __future__ import annotations


class BglxError(RuntimeError):
    """Base class for a failure caused by an input, archive or device."""


class PackError(BglxError):
    """The package is not usable, or cannot be read or written safely."""


class DeviceError(BglxError):
    """An adb command or device path is not usable."""


class AuditError(BglxError):
    """A package could not be audited."""


__all__ = ["BglxError", "PackError", "DeviceError", "AuditError"]
