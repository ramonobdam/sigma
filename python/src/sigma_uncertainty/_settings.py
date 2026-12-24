# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The settings that are used for the calculations"""

import operator


class Settings:
    """The settings of a project

    Sigma checks the ranges when the project is validated or calculated.

    Args:
        truncate_dof: Truncate the effective degrees of freedom to the next
            lower integer.
        mc_digits: Monte Carlo significant digits (1 to 3).
        mc_batch_size: Monte Carlo batch size (100 to 1,000,000).
        mc_max_batches: Monte Carlo maximum number of batches (10 to 100,000).

    Raises:
        TypeError: A value has the wrong type.
    """

    __slots__ = (
        "_mc_batch_size",
        "_mc_digits",
        "_mc_max_batches",
        "_truncate_dof",
    )

    def __init__(
        self,
        *,
        truncate_dof=True,
        mc_digits=2,
        mc_batch_size=100_000,
        mc_max_batches=1_000,
    ):
        self.truncate_dof = truncate_dof
        self.mc_digits = mc_digits
        self.mc_batch_size = mc_batch_size
        self.mc_max_batches = mc_max_batches

    def __repr__(self):
        return (
            f"Settings(truncate_dof={self.truncate_dof!r}, "
            f"mc_digits={self.mc_digits!r}, "
            f"mc_batch_size={self.mc_batch_size!r}, "
            f"mc_max_batches={self.mc_max_batches!r})"
        )

    @property
    def truncate_dof(self):
        """True to truncate the effective degrees of freedom"""
        return self._truncate_dof

    @truncate_dof.setter
    def truncate_dof(self, value):
        # Any text counts as true, also "false", so only True and False are
        # accepted
        if not isinstance(value, bool):
            raise TypeError(
                "truncate_dof must be True or False, not "
                f"{type(value).__name__}"
            )
        self._truncate_dof = value

    @property
    def mc_digits(self):
        """The Monte Carlo significant digits"""
        return self._mc_digits

    @mc_digits.setter
    def mc_digits(self, value):
        self._mc_digits = whole_number("mc_digits", value)

    @property
    def mc_batch_size(self):
        """The Monte Carlo batch size"""
        return self._mc_batch_size

    @mc_batch_size.setter
    def mc_batch_size(self, value):
        self._mc_batch_size = whole_number("mc_batch_size", value)

    @property
    def mc_max_batches(self):
        """The Monte Carlo maximum number of batches"""
        return self._mc_max_batches

    @mc_max_batches.setter
    def mc_max_batches(self, value):
        self._mc_max_batches = whole_number("mc_max_batches", value)


def setting_options(settings):
    """Returns the command-line options of Sigma for the settings

    All settings are given, so Sigma doesn't use those of the application.

    Args:
        settings: Settings object.
    """
    return [
        "--truncatedof",
        "true" if settings.truncate_dof else "false",
        "--mcdigits",
        str(settings.mc_digits),
        "--mcbatchsize",
        str(settings.mc_batch_size),
        "--mcmaxbatches",
        str(settings.mc_max_batches),
    ]


def monte_carlo_settings(settings, digits, batch_size, max_batches):
    """Returns a copy of the settings for one call of run_monte_carlo()

    Args:
        settings: Settings object.
        digits: Replaces mc_digits, unless it's None.
        batch_size: Replaces mc_batch_size, unless it's None.
        max_batches: Replaces mc_max_batches, unless it's None.

    Raises:
        TypeError: A value has the wrong type.
    """
    return Settings(
        truncate_dof=settings.truncate_dof,
        mc_digits=settings.mc_digits if digits is None else digits,
        mc_batch_size=(
            settings.mc_batch_size if batch_size is None else batch_size
        ),
        mc_max_batches=(
            settings.mc_max_batches if max_batches is None else max_batches
        ),
    )


def whole_number(name, value):
    """Returns the value of a setting that must be a whole number, as int

    A float without decimals, such as 1e6, is also accepted. Sigma checks the
    range.

    Args:
        name: Name of the setting, for the message of the error.
        value: The value to convert.

    Raises:
        TypeError: The value is not a whole number.
    """
    if isinstance(value, float) and value.is_integer():
        return int(value)
    try:
        return operator.index(value)
    except TypeError:
        raise TypeError(
            f"{name} must be a whole number, not {value!r}"
        ) from None
