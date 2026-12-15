# --------------------------------------------------------------------
# Copyright (C) 2026 - Anas Hafid
# This file is part of a modified version of code_aster.
#
# code_aster is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# code_aster is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with code_aster.  If not, see <http://www.gnu.org/licenses/>.
# --------------------------------------------------------------------

from ..Objects import Mesh
from ..Supervis import ExecuteCommand


class TendonMesh(ExecuteCommand):
    """Command that creates the mesh of a prestressing tendon along beam elements,
    as a :class:`~code_aster.Objects.Mesh`."""

    command_name = "DEFI_MAILLAGE_CABLE"

    def create_result(self, keywords):
        """Initialize the result.

        Arguments:
            keywords (dict): User's keywords.
        """
        self._result = Mesh()

    def post_exec(self, keywords):
        """Build the mesh.

        Arguments:
            keywords (dict): User's keywords.
        """
        self._result.build()


DEFI_MAILLAGE_CABLE = TendonMesh.run
