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
# Messages of CALC_TRAFIC_NL.

from ..Utilities import _

cata_msg = {
    1: _(
        """
CALC_TRAFIC n'a placé aucune charge %(k1)s pour l'extrême %(k2)s de la ligne
ou de la surface d'influence tangente : l'extrême est atteint tablier vide. Le
placement ne peut pas être vérifié en non linéaire.
"""
    ),
    2: _(
        """
Charge %(k1)s : les placements proposés sur les lignes ou surfaces tangentes
forment un cycle : un placement déjà calculé est proposé de nouveau, sans être
celui de l'itération précédente. Le placement retenu est le plus défavorable des
placements calculés en non linéaire ; il n'est pas garanti être l'optimum non
linéaire.
"""
    ),
    3: _(
        """
Charge %(k1)s : le placement n'est pas stabilisé après %(i1)d itérations. Le
placement retenu est le plus défavorable des placements calculés en non linéaire.
"""
    ),
    5: _(
        """
Charge %(k1)s, itération %(i1)d : effet sur la ligne ou la surface tangente
%(r1)g, effet non linéaire %(r2)g.
"""
    ),
}
