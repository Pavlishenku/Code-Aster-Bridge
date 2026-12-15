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

# Messages of the exact elastic catenary element (modelisation CABLE_CATENAIRE).

from ..Utilities import _

cata_msg = {
    1: _(
        """
Modélisation CABLE_CATENAIRE : la pesanteur du matériau est nulle.
Le poids propre fait partie de l'élément : renseignez PESA_X, PESA_Y, PESA_Z sous le
mot-clé facteur CABLE de DEFI_MATERIAU, ainsi que RHO sous ELAS.
"""
    ),
    2: _(
        """
Modélisation CABLE_CATENAIRE : la tension N_INIT de AFFE_CARA_ELEM / CABLE doit être
strictement positive. Elle donne la composante horizontale de la tension de la caténaire
dans la géométrie du maillage (la tension à l'extrémité basse si la corde est verticale),
d'où l'on déduit sa longueur à vide.
"""
    ),
    3: _(
        """
Modélisation CABLE_CATENAIRE : les deux noeuds de l'élément sont confondus.
"""
    ),
    4: _(
        """
Modélisation CABLE_CATENAIRE : la longueur à vide de l'élément n'a pas pu être déduite
de sa géométrie et de N_INIT (pas de convergence de la caténaire élastique).
"""
    ),
    5: _(
        """
Modélisation CABLE_CATENAIRE : une force répartie FORCE_POUTRE ne peut être appliquée
qu'en charge suiveuse (TYPE_CHARGE='SUIV' sous EXCIT de STAT_NON_LINE ou DYNA_NON_LINE).
L'élément intègre la charge à l'équation de la caténaire, à la géométrie courante.
"""
    ),
    6: _(
        """
Modélisation CABLE_CATENAIRE : FORCE_POUTRE n'est accepté qu'en forces (TYPE_CHARGE='FORCE'),
dans le repère global (FX, FY, FZ) ou dans le repère de la corde du maillage (N, VY, VZ),
ou en vent (TYPE_CHARGE='VENT') donné par des fonctions (AFFE_CHAR_MECA_F).
Un câble n'a pas de raideur de flexion ni de torsion : un moment réparti ne peut pas y être
équilibré.
"""
    ),
    7: _(
        """
Modélisation CABLE_CATENAIRE : la caténaire chargée par FORCE_POUTRE n'a pas d'équilibre
tendu pour la corde courante de l'élément (pas de convergence, ou tension nulle en un
point). La charge répartie est peut-être trop forte devant la tension du câble.
"""
    ),
    8: _(
        """
POST_CABLE : le groupe de mailles %(k1)s n'existe pas dans le maillage du résultat.
"""
    ),
    9: _(
        """
POST_CABLE : la maille %(k1)s n'est pas un élément de modélisation CABLE_CATENAIRE.
"""
    ),
    10: _(
        """
POST_CABLE : le champ de matériau ou les caractéristiques élémentaires du numéro d'ordre
%(i1)d ne sont pas connus du résultat, ou une maille n'a pas de matériau.
"""
    ),
    11: _(
        """
POST_CABLE : la maille %(k1)s porte plusieurs chargements FORCE_POUTRE au numéro d'ordre
%(i1)d. La caténaire chargée n'est exacte que pour une seule charge répartie par élément :
chaque chargement donne au calcul l'écart entre la caténaire pesante et la caténaire sous
cette seule charge, et ces écarts ne s'ajoutent pas. Regroupez les charges réparties de
l'élément dans un seul chargement, sous une seule occurrence de FORCE_POUTRE.
"""
    ),
    12: _(
        """
POST_CABLE : le champ DEPL du résultat %(k1)s est absent au numéro d'ordre %(i1)d.
"""
    ),
    13: _(
        """
POST_CABLE : la caténaire de la maille %(k1)s n'a pas d'équilibre tendu pour sa corde au
numéro d'ordre %(i1)d (pas de convergence, ou tension nulle en un point).
"""
    ),
}
