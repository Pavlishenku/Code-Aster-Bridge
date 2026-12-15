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

# Messages of CALC_LIGNE_INFL.

from ..Utilities import _

cata_msg = {
    1: _(
        """
Le vecteur DIRECTION est nul : il doit définir la direction de la force unitaire.
"""
    ),
    3: _(
        """
Le groupe de noeuds %(k1)s n'existe pas dans le maillage %(k2)s.
"""
    ),
    4: _(
        """
Le chemin de roulement %(k1)s doit comporter au moins deux noeuds.
"""
    ),
    5: _(
        """
Les noeuds consécutifs %(k1)s et %(k2)s du chemin de roulement sont confondus.
Le groupe doit être ordonné le long du chemin (DEFI_GROUP, OPTION='NOEUD_ORDO')
et chaque noeud n'y figurer qu'une fois.
"""
    ),
    6: _(
        """
Le noeud %(k1)s du chemin de roulement n'a pas de degré de liberté %(k2)s
dans la numérotation de la matrice, alors que la direction de la force en a besoin.
"""
    ),
    7: _(
        """
Ligne d'influence : %(i1)d positions de la force unitaire le long du chemin %(k1)s,
longueur développée %(r1)f.
"""
    ),
    8: _(
        """
Surface d'influence : %(i1)d positions de la force unitaire sur les noeuds du groupe %(k1)s.
Le paramètre INST du résultat est le rang du noeud chargé dans le groupe.
"""
    ),
    9: _(
        """
Les mots-clés CHAM_MATER et CARA_ELEM sont obligatoires avec EFFET : les lignes
d'influence par le principe de Müller-Breslau sont évaluées dans les poutres du chemin.
"""
    ),
    10: _(
        """
Le groupe %(k1)s doit contenir un seul noeud (EFFET %(k2)s).
"""
    ),
    11: _(
        """
Le groupe %(k1)s doit contenir une seule maille de poutre (EFFET %(k2)s).
"""
    ),
    12: _(
        """
Le noeud %(k1)s n'est pas une extrémité de la maille %(k2)s : donner la section par ABSC.
"""
    ),
    13: _(
        """
L'abscisse de la section, %(r1)f, dépasse la longueur %(r2)f de la maille %(k1)s.
"""
    ),
    14: _(
        """
Lignes d'influence par le principe de Müller-Breslau : %(i1)d effets, une résolution
par effet ; %(i2)d lignes de table le long du chemin %(k1)s.
"""
    ),
}
