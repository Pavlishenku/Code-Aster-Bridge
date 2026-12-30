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
    15: _(
        """
Aucune maille du groupe %(k2)s ne contient le noeud du groupe %(k1)s.
"""
    ),
    16: _(
        """
EFFET %(k1)s : le point (%(r1)f, %(r2)f, %(r3)f) n'est dans aucune maille de coque du groupe
GROUP_MA contenant la direction DIRECTION. Vérifiez ORIGINE et DIRECTION, ou étendez GROUP_MA.
"""
    ),
    17: _(
        """
EFFET %(k1)s : deux points d'extrapolation ont la même DISTANCE.
"""
    ),
    18: _(
        """
La maille %(k1)s n'a pas d'épaisseur de coque dans CARA_ELEM : les contraintes en face
supérieure ou inférieure ne concernent que les coques homogènes.
"""
    ),
    19: _(
        """
EFFET %(k3)s : la composante %(k1)s n'existe pas dans le champ EFGE_ELNO de la maille %(k2)s.
"""
    ),
    20: _(
        """
EFFET %(k1)s : AXE_X et AXE_Y sont nuls ou parallèles.
"""
    ),
    21: _(
        """
EFFET %(k1)s : la coupe doit séparer deux parties. Les noeuds du groupe %(k3)s doivent être
reliés à des mailles du groupe %(k2)s et à des mailles hors de ce groupe.
"""
    ),
    22: _(
        """
Le groupe %(k1)s n'existe pas ou est vide (EFFET %(k2)s).
"""
    ),
    23: _(
        """
Les mots-clés CHAM_MATER et CARA_ELEM sont obligatoires avec EFFET : le chargement conjugué
des efforts est calculé à partir des éléments.
"""
    ),
    24: _(
        """
La matrice est issue de l'option %(k1)s. Les efforts et contraintes demandés par EFFET sont ceux
de l'élasticité linéaire : fournissez la matrice de RIGI_MECA. Pour un état non linéaire, utilisez
CALC_SURF_INFL sans EFFET puis CALC_EFFORT_TANG.
"""
    ),
    25: _(
        """
Surfaces d'influence par solution adjointe : %(i1)d effets, une résolution par effet, aux
%(i2)d noeuds du groupe %(k1)s.
"""
    ),
    26: _(
        """
Le résultat %(k1)s ne contient pas de caractéristiques élémentaires : renseignez CARA_ELEM.
"""
    ),
    27: _(
        """
Le champ EFGE_ELNO du résultat %(k1)s n'existe pas au numéro d'ordre %(i1)d : calculez-le par
CALC_CHAMP (CONTRAINTE='EFGE_ELNO').
"""
    ),
}
