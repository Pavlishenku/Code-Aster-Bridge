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

from ..Commons import *
from ..Language.DataStructure import *
from ..Language.Syntax import *

CALC_MODULE_ERNST = OPER(
    nom="CALC_MODULE_ERNST",
    op=13,
    sd_prod=table_sdaster,
    fr=tr(
        "Module équivalent d'Ernst (tangent et sécant) des haubans modélisés en "
        "barres ou en câbles, dans l'état de tension d'un résultat"
    ),
    reentrant="n",
    RESULTAT=SIMP(statut="o", typ=(evol_elas, evol_noli, mult_elas)),
    CARA_ELEM=SIMP(statut="o", typ=cara_elem),
    CHAM_MATER=SIMP(statut="o", typ=cham_mater),
    GROUP_MA=SIMP(statut="o", typ=grma),
    # default: the last order of RESULTAT
    NUME_ORDRE=SIMP(statut="f", typ="I"),
    # final state of the secant modulus
    NUME_ORDRE_FIN=SIMP(statut="f", typ="I"),
    PESANTEUR=FACT(
        statut="o",
        GRAVITE=SIMP(statut="o", typ="R", val_min=0.0),
        DIRECTION=SIMP(statut="o", typ="R", min=3, max=3),
    ),
    # chord of the cables on the deformed or the initial geometry
    GEOMETRIE=SIMP(statut="f", typ="TXM", defaut="DEFORMEE", into=("DEFORMEE", "INITIALE")),
    # sag parameter w l / T above which an alarm is emitted
    CHI_MAXI=SIMP(statut="f", typ="R", defaut=0.1, val_min=0.0),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
