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

POST_BARRE = OPER(
    nom="POST_BARRE",
    op=11,
    sd_prod=table_sdaster,
    fr=tr(
        "Efforts intérieurs et déplacements en tout point des éléments de "
        "poutre, charges en travée de CALC_CHAR_BARRE comprises"
    ),
    reentrant="n",
    regles=(EXCLUS("NB_POINT", "ABSC_REL"),),
    RESULTAT=SIMP(statut="o", typ=(evol_elas, mult_elas)),
    CARA_ELEM=SIMP(statut="o", typ=cara_elem),
    CHAM_MATER=SIMP(statut="o", typ=cham_mater),
    GROUP_MA=SIMP(statut="o", typ=grma),
    NUME_ORDRE=SIMP(statut="f", typ="I", max="**"),
    # default: 11 stations per element
    NB_POINT=SIMP(statut="f", typ="I", val_min=2),
    ABSC_REL=SIMP(statut="f", typ="R", max="**", val_min=0.0, val_max=1.0),
    CHARGE_BARRE=FACT(
        statut="f",
        max="**",
        TABLE=SIMP(statut="o", typ=table_sdaster),
        COEF=SIMP(statut="f", typ="R", defaut=1.0),
        NUME_ORDRE=SIMP(statut="f", typ="I", max="**"),
    ),
    # loads of the analysis inside the elements (FORCE_POUTRE, PESANTEUR,
    # thermal expansion; PRE_EPSI on POU_COURBE), read from the result
    CHARGE_CALCUL=SIMP(statut="f", typ="TXM", defaut="OUI", into=("OUI", "NON")),
    # axes of the displacements (the internal forces are in the local axes)
    REPERE=SIMP(statut="f", typ="TXM", defaut="GLOBAL", into=("GLOBAL", "LOCAL")),
    # relative gap allowed between the displacement integrated to node 2
    # and the computed one
    PRECISION=SIMP(statut="f", typ="R", defaut=1.0e-6, val_min=0.0),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
