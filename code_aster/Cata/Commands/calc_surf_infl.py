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

CALC_SURF_INFL = OPER(
    nom="CALC_SURF_INFL",
    op=198,
    sd_prod=evol_elas,
    fr=tr(
        "Surfaces d'influence : déplacements et réactions pour une force unitaire "
        "posée successivement sur chaque noeud d'une grille du tablier"
    ),
    reentrant="n",
    MATR_RIGI=SIMP(statut="o", typ=matr_asse_depl_r),
    CHAM_MATER=SIMP(statut="f", typ=cham_mater),
    CARA_ELEM=SIMP(statut="f", typ=cara_elem),
    GROUP_NO=SIMP(statut="o", typ=grno),
    DIRECTION=SIMP(statut="f", typ="R", min=3, max=3, defaut=(0.0, 0.0, -1.0)),
    SOLVEUR=C_SOLVEUR("MECA_STATIQUE"),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
