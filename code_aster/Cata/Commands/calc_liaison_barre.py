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

_EXTR_BARRE = {
    "statut": "o",
    "max": "**",
    "GROUP_MA": SIMP(statut="o", typ=grma),
    "GROUP_NO": SIMP(statut="o", typ=grno),
    # offset of the detached end from its node (global axes), as given to
    # CREA_MAILLAGE / EXTR_BARRE
    "EXCENTREMENT": SIMP(statut="f", typ="R", min=3, max=3),
    # released components, in the local axes of the cell
    "DDL_LIBRE": SIMP(
        statut="f",
        typ="TXM",
        max=6,
        validators=NoRepeat(),
        into=("DX", "DY", "DZ", "DRX", "DRY", "DRZ"),
    ),
}

CALC_LIAISON_BARRE = OPER(
    nom="CALC_LIAISON_BARRE",
    op=12,
    sd_prod=table_sdaster,
    fr=tr(
        "Relations cinématiques entre les extrémités détachées des poutres et "
        "leurs noeuds : relâchements en axes locaux, excentrements rigides"
    ),
    reentrant="n",
    MODELE=SIMP(statut="o", typ=modele_sdaster),
    CARA_ELEM=SIMP(statut="o", typ=cara_elem),
    EXTR_BARRE=FACT(**_EXTR_BARRE),
    # tolerance on the position of the detached end, relative to the cell length
    PRECISION=SIMP(statut="f", typ="R", defaut=1.0e-6, val_min=0.0),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
