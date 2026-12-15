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

CALC_REGLAGE = OPER(
    nom="CALC_REGLAGE",
    op=9,
    sd_prod=table_sdaster,
    fr=tr(
        "Réglage par matrice d'influence : facteurs d'actions unitaires "
        "(précontrainte de câbles, déplacements imposés) atteignant des cibles, "
        "avec bornes et inégalités"
    ),
    reentrant="n",
    BASE=FACT(
        statut="f",
        max="**",
        RESULTAT=SIMP(statut="o", typ=resultat_sdaster),
        NUME_ORDRE=SIMP(statut="f", typ="I", defaut=1),
    ),
    INCONNUE=FACT(
        statut="o",
        max="**",
        RESULTAT=SIMP(statut="o", typ=resultat_sdaster),
        NUME_ORDRE=SIMP(statut="f", typ="I", defaut=1),
        NOM=SIMP(statut="f", typ="TXM", validators=LongStr(1, 24)),
        COUT=SIMP(statut="f", typ="R", defaut=0.0, val_min=0.0),
        VALE_MIN=SIMP(statut="f", typ="R"),
        VALE_MAX=SIMP(statut="f", typ="R"),
        # column (RESULTAT - RESU_REFE) / PAS: finite difference around a state
        RESU_REFE=SIMP(statut="f", typ=resultat_sdaster),
        NUME_ORDRE_REFE=SIMP(statut="f", typ="I", defaut=1),
        PAS=SIMP(statut="f", typ="R", defaut=1.0),
    ),
    CIBLE=FACT(
        statut="o",
        max="**",
        regles=(UN_PARMI("GROUP_NO", "GROUP_MA"),),
        GROUP_NO=SIMP(statut="f", typ=grno),
        GROUP_MA=SIMP(statut="f", typ=grma),
        NOM_CHAM=SIMP(
            statut="f",
            typ="TXM",
            defaut="DEPL",
            into=("DEPL", "REAC_NODA", "FORC_NODA", "SIEF_ELGA", "SIEF_ELNO", "EFGE_ELNO"),
        ),
        # element fields: Gauss point (ELGA) or element node (ELNO), sub-point
        POINT=SIMP(statut="f", typ="I", defaut=1, val_min=1),
        SOUS_POINT=SIMP(statut="f", typ="I", defaut=1, val_min=1),
        NOM_CMP=SIMP(statut="o", typ="TXM"),
        VALE=SIMP(statut="o", typ="R"),
        TYPE=SIMP(
            statut="f",
            typ="TXM",
            defaut="EGAL",
            into=("EGAL", "MOINDRE_CARRE", "INFERIEUR", "SUPERIEUR"),
        ),
        POIDS=SIMP(statut="f", typ="R", defaut=1.0, val_min=0.0),
        NOM=SIMP(statut="f", typ="TXM", validators=LongStr(1, 24)),
    ),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
