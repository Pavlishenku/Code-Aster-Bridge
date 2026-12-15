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


# Messages of CALC_REGLAGE.

from ..Utilities import _

cata_msg = {
    1: _(
        """
Le champ %(k2)s du résultat %(k1)s n'existe pas au numéro d'ordre %(i1)d.
"""
    ),
    2: _(
        """
Le groupe de noeuds %(k1)s doit exister et contenir un seul noeud.
"""
    ),
    3: _(
        """
Sans cible de type MOINDRE_CARRE ni COUT, il faut autant de cibles de type EGAL
que d'inconnues (%(i1)d cibles pour %(i2)d inconnues).
"""
    ),
    4: _(
        """
Le système de réglage est singulier : des cibles sont dépendantes ou des inconnues
ne sont pas déterminées par les cibles. Modifiez les cibles, ou ajoutez des termes
de moindres carrés ou un COUT sur les inconnues.
"""
    ),
    5: _(
        """
La composante %(k2)s n'existe pas au noeud du groupe %(k1)s.
"""
    ),
    6: _(
        """
Le champ %(k1)s : les champs aux noeuds (DEPL, REAC_NODA, FORC_NODA) se ciblent
par GROUP_NO, les champs par élément (SIEF_ELGA, SIEF_ELNO, EFGE_ELNO) par GROUP_MA.
"""
    ),
    7: _(
        """
Le groupe de mailles %(k1)s doit exister et contenir une seule maille.
"""
    ),
    8: _(
        """
La composante %(k2)s n'existe pas au point demandé de la maille du groupe %(k1)s.
"""
    ),
    9: _(
        """
Le pas PAS d'une inconnue ne doit pas être nul.
"""
    ),
    10: _(
        """
La borne VALE_MIN de l'inconnue %(k1)s dépasse sa borne VALE_MAX.
"""
    ),
    11: _(
        """
Une inégalité violée (cible INFERIEUR ou SUPERIEUR, borne VALE_MIN ou VALE_MAX)
dépend des égalités et des inégalités déjà actives : les contraintes du réglage
sont incompatibles, ou redondantes en ce point.

Conseil :
    Relâchez une cible EGAL, une borne ou une inégalité, ou ajoutez un COUT ou
    des termes de moindres carrés pour laisser des degrés de liberté.
"""
    ),
    12: _(
        """
La méthode des contraintes actives n'a pas convergé en %(i1)d itérations.
"""
    ),
}
