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

from ..Objects import NonLinearResult
from ..Supervis import ExecuteCommand


class TangentInternalForces(ExecuteCommand):
    """Command that computes the increments of the internal forces produced by
    displacement increments about an equilibrium state of a nonlinear result."""

    command_name = "CALC_EFFORT_TANG"

    def create_result(self, keywords):
        """Initialize the result.

        Arguments:
            keywords (dict): User's keywords.
        """
        self._result = NonLinearResult()

    def post_exec(self, keywords):
        """Attach the model, the material field and the elementary
        characteristics of the state to the result.

        Arguments:
            keywords (dict): User's keywords.
        """
        state = keywords["ETAT"][0]["RESULTAT"]
        index = state.getLastIndex()
        self._result.setModel(state.getModel(index), exists_ok=True)
        self._result.setMaterialField(state.getMaterialField(index), exists_ok=True)
        cara = state.getElementaryCharacteristics(index)
        if cara is not None:
            self._result.setElementaryCharacteristics(cara, exists_ok=True)
        self._result.build()


CALC_EFFORT_TANG = TangentInternalForces.run
