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


# Messages of the beam element on a circular arc (POU_COURBE).

from ..Utilities import _

cata_msg = {
    1: _(
        """
Modélisation POU_COURBE : la maille %(k1)s est dégénérée.
L'arc de l'élément est le cercle qui passe par les nœuds extrêmes 1 et 2 et par le nœud
milieu 3 de la maille SEG3 (un segment si les trois nœuds sont alignés). Les nœuds doivent
être distincts et le nœud milieu doit se trouver entre les nœuds extrêmes sur l'arc.
"""
    ),
    2: _(
        """
Modélisation POU_COURBE : la matrice de souplesse de la maille %(k1)s est singulière.
Vérifiez les caractéristiques de la section (A, IY, IZ, JX de AFFE_CARA_ELEM / POUTRE) et le
module d'Young du matériau.
"""
    ),
    3: _(
        """
Modélisation POU_COURBE : la masse volumique RHO du matériau de la maille %(k1)s est nulle
ou absente. Elle est nécessaire au calcul de la masse et de la pesanteur.
"""
    ),
    4: _(
        """
Modélisation POU_COURBE : PRE_EPSI avec VECT_2 n'est pas pris en charge (maille %(k1)s).
Les courbures KY et KZ sont données dans le repère local de l'élément, qui suit l'arc.
"""
    ),
    5: _(
        """
Modélisation POU_COURBE : l'élément est élastique linéaire en petites déformations.
Le comportement RELATION = '%(k1)s', DEFORMATION = '%(k2)s' n'est pas pris en charge :
utilisez RELATION = 'ELAS' et DEFORMATION = 'PETIT'.
"""
    ),
    6: _(
        """
Modélisation POU_COURBE : FORCE_POUTRE avec TYPE_CHARGE = 'VENT' n'est pas pris en charge
(maille %(k1)s). Donnez la force du vent par unité de longueur (TYPE_CHARGE = 'FORCE').
"""
    ),
    7: _(
        """
DEFI_CABLE_BP : la maille SEG3 %(k1)s du béton porte l'élément %(k2)s.
Un béton représenté par des mailles SEG3 doit être modélisé en POU_COURBE : la liaison du
câble utilise les fonctions de forme exactes de cet élément.
"""
    ),
    8: _(
        """
DEFI_CABLE_BP : aucun matériau n'est affecté à la maille %(k1)s du béton (POU_COURBE).
"""
    ),
    9: _(
        """
Modélisation POU_COURBE : les charges appliquées à l'intérieur d'un même élément définissent
plus de 254 abscisses de début, de fin ou d'application. Découpez l'élément en plusieurs
mailles.
"""
    ),
    10: _(
        """
Modélisation POU_COURBE : plus de huit chargements FORCE_POUTRE donnés par des fonctions
s'appliquent au même élément dans le même calcul. Regroupez-les dans un seul chargement.
"""
    ),
    11: _(
        """
POST_BARRE : plus d'un chargement PRE_EPSI donné par des fonctions s'applique à la maille
%(k1)s (POU_COURBE) au numéro d'ordre %(i1)d. Regroupez-les dans un seul chargement.
"""
    ),
    12: _(
        """
POST_BARRE : la maille %(k1)s (POU_COURBE) reçoit au numéro d'ordre %(i1)d un chargement
FORCE_POUTRE avec TYPE_CHARGE = 'VENT', qui n'est pas pris en charge par cet élément.
"""
    ),
}
