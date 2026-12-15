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


# Messages of CALC_MODULE_ERNST and AFFE_MATERIAU_ERNST.

from ..Utilities import _

cata_msg = {
    1: _(
        """
PESANTEUR : la direction de la pesanteur est nulle.
"""
    ),
    2: _(
        """
Le groupe de mailles %(k1)s n'existe pas dans le maillage du modèle.
"""
    ),
    3: _(
        """
La maille %(k1)s porte l'élément %(k2)s : seuls les éléments de barre et de câble
(modélisations BARRE, 2D_BARRE et CABLE) sont traités.
"""
    ),
    4: _(
        """
La section de la maille %(k1)s n'est pas définie ou n'est pas strictement positive
dans CARA_ELEM (BARRE ou CABLE).
"""
    ),
    5: _(
        """
Aucun matériau élastique (ELAS) n'est affecté à la maille %(k1)s.
"""
    ),
    6: _(
        """
Le matériau %(k1)s de la maille %(k2)s ne définit pas la masse volumique RHO :
le poids propre du câble est nécessaire au module d'Ernst.
"""
    ),
    7: _(
        """
Le champ %(k2)s du résultat %(k1)s n'existe pas au numéro d'ordre %(i1)d.
"""
    ),
    8: _(
        """
Maille %(k1)s : le paramètre de flèche chi = w l / T vaut %(r1)g, au-delà de
CHI_MAXI = %(r2)g.

Le module d'Ernst approche la raideur de corde de la chaînette élastique avec une
erreur relative d'environ chi² / 5.

Conseil :
    Pour un câble aussi peu tendu, modélisez la chaînette (maillage fin en éléments
    CABLE).
"""
    ),
    9: _(
        """
La maille %(k1)s n'est pas tendue au numéro d'ordre %(i1)d (tension %(r1)g) :
le module d'Ernst n'est défini que pour un câble tendu.
"""
    ),
    10: _(
        """
La table %(k1)s ne provient pas de CALC_MODULE_ERNST (colonne %(k2)s absente).
"""
    ),
    11: _(
        """
La maille %(i1)d de la table reçoit sous AFFE %(i2)d matériaux : le module d'Ernst
ne peut remplacer le module d'Young que d'un matériau unique.
"""
    ),
    12: _(
        """
Le module d'Young du matériau %(k1)s est une fonction (ELAS_FO) : le module
d'Ernst, constant, ne peut pas le remplacer en gardant les autres paramètres
élastiques fonctions.

Conseil :
    Définissez pour les haubans un matériau à élasticité constante (ELAS).
"""
    ),
}
