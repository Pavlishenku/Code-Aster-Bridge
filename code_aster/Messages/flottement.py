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

# Messages of CALC_FLOTTEMENT.

from ..Utilities import _

cata_msg = {
    1: _(
        """
La colonne %(k1)s manque dans la table des dérivées de Scanlan %(k2)s.
"""
    ),
    2: _(
        """
Les fréquences réduites K de la table %(k1)s doivent être strictement croissantes.
"""
    ),
    3: _(
        """
Il faut 0 < VITESSE_MIN < VITESSE_MAX.
"""
    ),
    4: _(
        """
Le problème aux valeurs propres de la méthode p-k n'a pas pu être résolu à la vitesse
%(r1)f.
"""
    ),
    5: _(
        """
Une branche est déjà instable à la vitesse minimale %(r1)f : la vitesse critique est
inférieure ; abaissez VITESSE_MIN.
"""
    ),
    6: _(
        """
Aucun flottement n'est détecté jusqu'à la vitesse %(r1)f.
"""
    ),
}
