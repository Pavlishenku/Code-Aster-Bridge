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


# Messages of CALC_REGLAGE_CABLE.

from ..Utilities import _

cata_msg = {
    1: _(
        """
Le matériau des mailles du groupe %(k1)s n'a pas de coefficient de dilatation
ALPHA non nul (ELAS) : le raccourcissement est imposé par une variation de
température, ALPHA est nécessaire.
"""
    ),
    2: _(
        """
Les mailles du groupe %(k1)s portent des coefficients ALPHA différents :
une inconnue doit porter sur un seul matériau.
"""
    ),
    3: _(
        """
Le champ de matériau ne doit pas porter de variable de commande : les
raccourcissements sont imposés par la température.
"""
    ),
    4: _(
        """
Réglage non linéaire, itération %(i1)d : incrément maximal %(r1)12.5e,
raccourcissement maximal %(r2)12.5e.
"""
    ),
    5: _(
        """
Le réglage non linéaire n'a pas convergé en %(i1)d itérations.
"""
    ),
}
