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

# Messages of CALC_PHASAGE.

from ..Utilities import _

cata_msg = {
    1: _(
        """
L'instant de fin de la phase %(k1)s (%(r1)f) doit être postérieur à celui de la
phase précédente (%(r2)f).
"""
    ),
    2: _(
        """
Le groupe de mailles %(k1)s est activé à la phase %(k2)s alors qu'il est déjà
actif.
"""
    ),
    3: _(
        """
Le groupe de mailles %(k1)s est désactivé à la phase %(k2)s alors qu'il n'est pas
actif.
"""
    ),
    4: _(
        """
Aucun élément n'est actif à la phase %(k1)s.
"""
    ),
    5: _(
        """
L'appui du groupe de noeuds %(k1)s est libéré à la phase %(k2)s alors qu'il n'a
pas été défini par BLOQUER.
"""
    ),
    6: _(
        """
La charge %(k1)s s'applique en partie sur des noeuds qui ne portent aucun élément
actif à la phase %(k2)s : cette partie serait perdue.

Conseil : restreignez la charge (GROUP_MA, GROUP_NO) aux éléments actifs, ou
appliquez-la à la phase où ces éléments sont activés.
"""
    ),
    7: _(
        """
Un âge (ACTIVER/AGE) est donné pour le groupe de mailles %(k1)s à la phase %(k2)s,
mais son comportement n'a pas la variable interne INST_ORIG (relation
BETON_FLUA_VIEIL) qui porte l'origine des âges.

Conseil : retirez AGE pour ce groupe, ou affectez-lui la relation BETON_FLUA_VIEIL.
"""
    ),
    8: _(
        """
La charge %(k1)s est appliquée à la phase %(k2)s alors qu'elle l'est déjà.
"""
    ),
    9: _(
        """
La charge %(k1)s est retirée à la phase %(k2)s alors qu'elle n'est pas appliquée.
"""
    ),
    10: _(
        """
Le câble %(k1)s est mis en tension à la phase %(k2)s alors qu'il l'est déjà.
"""
    ),
    11: _(
        """
Le câble %(k1)s est injecté à la phase %(k2)s alors qu'il n'a pas été mis en
tension à une phase précédente, ou qu'il est déjà injecté.

Conseil : l'injection d'un câble se fait à une phase postérieure à celle de sa mise
en tension (MISE_EN_TENSION).
"""
    ),
    12: _(
        """
Le câble %(k1)s n'est pas adhérent ou n'est pas maillé en SEG2 : CALC_PHASAGE ne
traite que les câbles adhérents (DEFI_CABLE_BP, ADHERENT='OUI') modélisés en barres.
"""
    ),
    13: _(
        """
À la phase %(k1)s, les mailles activées avec POSE='TANGENTE' forment une partie
rattachée à la structure existante en %(i1)d endroits séparés : la pose tangente
prolonge le mouvement d'un seul raccord (un noeud, ou un bord dont les noeuds sont
reliés par les mailles de la partie), un clavage entre deux consoles n'en a pas.

Conseil : activez cette partie avec POSE='PROJET', ou en plusieurs phases
rattachées chacune par un seul raccord.
"""
    ),
    14: _(
        """
L'instant %(r1)f de CONTRE_FLECHE n'est pas un instant du calcul.
"""
    ),
    15: _(
        """
Le câble %(k1)s est mis en tension en grands déplacements (DEFORMATION='GROT_GDEP') :
les relations cinématiques de DEFI_CABLE_BP sont établies dans la géométrie initiale
et ne valent qu'en petits déplacements.
"""
    ),
    16: _(
        """
Le groupe %(k1)s est activé en modélisation %(k2)s en grands déplacements
(DEFORMATION='GROT_GDEP') : la formulation de ces plaques, en rotations modérées autour du
maillage, ne permet pas la naissance d'un élément dans une position tournée.
Conseil : utilisez la modélisation COQUE_3D.
"""
    ),
    17: _(
        """
Deux phases portent le même nom %(k1)s : ACTIVER et BLOQUER désignent les phases par
leur nom, qui doit être unique.
"""
    ),
    18: _(
        """
La phase %(k2)s, donnée dans %(k1)s, n'est pas définie dans PHASE.
"""
    ),
}
