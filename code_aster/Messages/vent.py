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

# Messages of CALC_VENT.

from ..Utilities import _

cata_msg = {
    1: _(
        """
La région de vent %(k1)s n'est définie que par l'annexe nationale française (ANNEXE='FR').
"""
    ),
    2: _(
        """
La période de retour %(r1)f doit être strictement supérieure à 1 an.
"""
    ),
    3: _(
        """
La catégorie de terrain %(k1)s n'est pas définie par l'annexe %(k2)s.
"""
    ),
    4: _(
        """
La hauteur %(r1)f doit être strictement positive.
"""
    ),
    5: _(
        """
Tablier %(k1)s : le rapport b/d_tot = %(r1)f dépasse 12, limite de la figure 8.3 de
l'EN 1991-1-4 ; le coefficient de force y est prolongé par sa valeur constante.
"""
    ),
    6: _(
        """
La hauteur %(r1)f dépasse 200 m, limite de validité du profil de vent de l'EN 1991-1-4
(4.3.2).
"""
    ),
}
