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


# Messages of the beam element with exact non-uniform torsion (POU_D_TGV).

from ..Utilities import _

cata_msg = {
    1: _(
        """
La modélisation POU_D_TGV demande une constante de torsion JX et une inertie de
gauchissement JG strictement positives, ainsi qu'un module d'Young non nul.
Valeurs lues : JX = %(r1)g, JG = %(r2)g.
"""
    )
}
