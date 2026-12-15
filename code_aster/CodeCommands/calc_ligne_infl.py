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

from ..Objects import ElasticResult, Table
from ..Supervis import ExecuteCommand


class InfluenceLineCalculation(ExecuteCommand):
    """Command that computes the responses of a structure to a unit force
    moving along an ordered group of nodes (influence lines)."""

    command_name = "CALC_LIGNE_INFL"

    def create_result(self, keywords):
        """Initialize the result.

        Arguments:
            keywords (dict): Keywords arguments of user's keywords.
        """
        if keywords.get("EFFET"):
            self._result = Table()
        else:
            self._result = ElasticResult()

    def post_exec(self, keywords):
        """Attach the model, the material field, the elementary characteristics
        and the DOF numbering of the stiffness matrix to the result.

        Arguments:
            keywords (dict): User's keywords.
        """
        if keywords.get("EFFET"):
            self._result.build()
            return
        dofNum = keywords["MATR_RIGI"].getDOFNumbering()
        self._result.setModel(dofNum.getModel(), exists_ok=True)
        if "CHAM_MATER" in keywords:
            self._result.setMaterialField(keywords["CHAM_MATER"], exists_ok=True)
        if "CARA_ELEM" in keywords:
            self._result.setElementaryCharacteristics(keywords["CARA_ELEM"], exists_ok=True)
        # the fields are numbered as the matrix: share its equation numbering, which
        # may already be known by another result computed on the same matrix
        self._result.build(fnds=[dofNum.getEquationNumbering()])


CALC_LIGNE_INFL = InfluenceLineCalculation.run
