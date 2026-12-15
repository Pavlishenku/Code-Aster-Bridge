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

CALC_CONTRE_FLECHE = OPER(
    nom="CALC_CONTRE_FLECHE",
    op=25,
    sd_prod=maillage_sdaster,
    fr=tr(
        "Contre-flèche de fabrication : maillage de fabrication corrigé de l'écart "
        "entre la position déformée et la géométrie cible (une passe de point fixe)"
    ),
    reentrant="n",
    RESULTAT=SIMP(statut="o", typ=(evol_elas, evol_noli, mult_elas)),
    # default: the last order of RESULTAT
    NUME_ORDRE=SIMP(statut="f", typ="I"),
    MAILLAGE_CIBLE=SIMP(statut="o", typ=maillage_sdaster),
    GROUP_NO=SIMP(statut="o", typ=grno),
    DIRECTION=SIMP(statut="f", typ="R", min=3, max=3, defaut=(0.0, 0.0, 1.0)),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
