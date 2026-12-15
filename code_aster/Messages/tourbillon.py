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
# Messages of CALC_TOURBILLON.

from ..Utilities import _

cata_msg = {
    1: _(
        """
Les mailles de GROUP_MA (maillage %(k1)s) doivent former une seule chaîne ouverte de segments.
"""
    ),
    2: _(
        """
La composante %(k1)s du mode de numéro d'ordre %(i1)d est absente ou nulle sur GROUP_MA.
"""
    ),
    3: _(
        """
Le rapport d/b = %(r1)f est hors du domaine 0,5 à 10 de la figure E.1 de l'EN 1991-1-4
(l'extrapolation n'est pas permise) : donnez STROUHAL et C_LAT0.
"""
    ),
    4: _(
        """
Le profil de vent du site demande CATEGORIE_TERRAIN ou Z0 et Z_MIN.
"""
    ),
    5: _(
        """
Le calcul itératif de la longueur de corrélation n'a pas convergé pour le mode de numéro
d'ordre %(i1)d.
"""
    ),
}
