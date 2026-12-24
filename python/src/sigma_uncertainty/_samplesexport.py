# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The export of the Monte Carlo samples to CSV files"""

import os
import pathlib
import shutil
import uuid
import warnings

from ._errors import ProjectFileError, SigmaWarning


class SamplesExport:
    """Exports the samples via a temporary folder

    Sigma writes the files to the temporary folder, and move() moves them to
    their destination after the simulations. The folder is removed at the end
    of the with statement, also after an error or Ctrl+C, so no incomplete
    files are left behind when Sigma is stopped. A SigmaWarning is given when
    the folder can't be removed.

    Args:
        file: Path of the CSV file for one output parameter, or None.
        folder: Path of the folder with a CSV file for each output parameter,
            or None. Without file and folder, nothing is exported.

    Attributes:
        options: List with the command-line options of Sigma, available in the
            with statement.

    Raises:
        TypeError: file or folder is not a path.
        ProjectFileError: The destination can't be written. Raised at the start
            of the with statement, so before the simulations.
    """

    def __init__(self, *, file=None, folder=None):
        self._file = _absolute_path(file)
        self._folder = _absolute_path(folder)
        self._temporary = None
        self.options = []

    def __enter__(self):
        if self._file is None and self._folder is None:
            return self
        try:
            if self._file is not None:
                self._check_file()
                parent = self._file.parent
            else:
                parent = _existing_folder(self._folder)
            if not parent.is_dir():
                raise NotADirectoryError(f"the folder {parent} doesn't exist")
            # In the same place as the destination, so that moving a large file
            # only renames it. The tempfile module isn't used: on Windows, the
            # exported files would then only be accessible to the current user.
            temporary = parent / f".sigma-{uuid.uuid4().hex}"
            temporary.mkdir()
        except OSError as error:
            raise ProjectFileError(
                f"The Monte Carlo samples can't be exported: {error}"
            ) from error
        self._temporary = temporary
        if self._file is not None:
            self.options = [f"--export-samples={temporary / self._file.name}"]
        else:
            self.options = [f"--export-samples-dir={temporary}"]
        return self

    def __exit__(self, *error):
        if self._temporary is None:
            return
        # Not an error, which would hide the results or another error
        shutil.rmtree(self._temporary, ignore_errors=True)
        if os.path.exists(self._temporary):
            warnings.warn(
                f"The temporary folder {self._temporary} can't be removed",
                SigmaWarning,
                stacklevel=4,  # The line that calls run_monte_carlo()
            )

    def move(self):
        """Moves the files to their destination and replaces existing files

        Sigma only writes the files of simulations that succeed.

        Raises:
            ProjectFileError: One or more files can't be moved. The others are
                still moved.
        """
        if self._temporary is None:
            return
        problems = []
        for source in sorted(self._temporary.iterdir()):
            try:
                if self._file is not None:
                    destination = self._file
                else:
                    self._folder.mkdir(parents=True, exist_ok=True)
                    destination = self._folder / source.name
                os.replace(source, destination)
            except OSError as error:
                problems.append(
                    f"The Monte Carlo samples can't be exported: {error}"
                )
        if problems:
            raise ProjectFileError("\n".join(problems))

    def _check_file(self):
        # Raises an OSError if an existing file can't be replaced, e.g. because
        # it's open in Excel, or if it's a folder
        if self._file.exists():
            with open(self._file, "r+b"):
                pass


def _absolute_path(path):
    # Returns the path, independent of a later change of the current folder. A
    # link is followed, so that the file it refers to is replaced.
    if path is None:
        return None
    path = pathlib.Path(path)
    return path.resolve() if path.is_symlink() else path.absolute()


def _existing_folder(path):
    # Returns the path itself or the first parent that exists
    return next(item for item in (path, *path.parents) if item.exists())
