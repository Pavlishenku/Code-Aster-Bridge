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

# Messages of CALC_COMB_EUROCODE.

from ..Utilities import _

cata_msg = {
    1: _(
        """
Le nom d'action %(k1)s dépasse 10 caractères : il entre dans le nom des combinaisons,
limité à 24 caractères.
"""
    ),
    2: _(
        """
L'action %(k1)s est définie plusieurs fois sous VARIABLE.
"""
    ),
    3: _(
        """
Le cas %(k1)s est cité plusieurs fois : chaque cas appartient à une seule action.
"""
    ),
    4: _(
        """
%(k1)s : donnez une valeur pour tous les cas de l'action ou une valeur par cas
(%(i1)d cas).
"""
    ),
    5: _(
        """
Le nombre d'actions variables est limité à 62.
"""
    ),
    6: _(
        """
INCOMPATIBILITE : l'action %(k1)s n'est pas définie sous VARIABLE.
"""
    ),
    7: _(
        """
%(k1)s : les coefficients psi sont compris entre 0 et 1.
"""
    ),
    8: _(
        """
FOURCHETTE='BPEL' : NOM_CAS donne deux cas, l'effet de la précontrainte initiale P0
puis celui de la précontrainte probable Pm à l'instant considéré.
"""
    ),
    9: _(
        """
La situation %(k1)s demande au moins une action : ACCIDENTELLE pour ELU_ACCIDENTEL,
SISMIQUE pour ELU_SISMIQUE.
"""
    ),
}
