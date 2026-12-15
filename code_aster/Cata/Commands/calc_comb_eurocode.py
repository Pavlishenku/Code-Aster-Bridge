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

CALC_COMB_EUROCODE = OPER(
    nom="CALC_COMB_EUROCODE",
    op=43,
    sd_prod=table_sdaster,
    fr=tr(
        "Combinaisons d'actions de l'EN 1990 (ELU fondamental, EQU, GEO, accidentel et "
        "sismique, ELS caractéristique, fréquent et quasi-permanent) : table des "
        "coefficients"
    ),
    reentrant="n",
    regles=(AU_MOINS_UN("PERMANENTE", "VARIABLE"),),
    PERMANENTE=FACT(
        statut="f",
        max="**",
        NOM_CAS=SIMP(statut="o", typ="TXM", max="**", validators=NoRepeat()),
        GAMMA_SUP=SIMP(statut="f", typ="R", defaut=1.35),
        GAMMA_INF=SIMP(statut="f", typ="R", defaut=1.0),
        # EN 1990 A2, tables A2.4(A) (EQU) and A2.4(C) (GEO)
        GAMMA_SUP_EQU=SIMP(statut="f", typ="R", defaut=1.05),
        GAMMA_INF_EQU=SIMP(statut="f", typ="R", defaut=0.95),
        GAMMA_SUP_GEO=SIMP(statut="f", typ="R", defaut=1.0),
        GAMMA_INF_GEO=SIMP(statut="f", typ="R", defaut=1.0),
    ),
    PRECONTRAINTE=FACT(
        statut="f",
        max="**",
        NOM_CAS=SIMP(statut="o", typ="TXM", max="**", validators=NoRepeat()),
        GAMMA=SIMP(statut="f", typ="R", defaut=1.0, fr=tr("Coefficient à l'ELU")),
        # characteristic values: EN 1992-1-1 5.10.9 (r_sup, r_inf) or BPEL (P1, P2)
        FOURCHETTE=SIMP(statut="f", typ="TXM", into=("EC2_POST_TENSION", "EC2_PRETENSION", "BPEL")),
        b_coef=BLOC(
            condition="""not exists("FOURCHETTE")""",
            COEF_SUP=SIMP(statut="f", typ="R", defaut=1.0, fr=tr("Coefficient supérieur à l'ELS")),
            COEF_INF=SIMP(statut="f", typ="R", defaut=1.0, fr=tr("Coefficient inférieur à l'ELS")),
        ),
    ),
    VARIABLE=FACT(
        statut="f",
        max="**",
        NOM_ACTION=SIMP(statut="o", typ="TXM"),
        NOM_CAS=SIMP(statut="o", typ="TXM", max="**", validators=NoRepeat()),
        # one value for all the cases of the action, or one per case
        PSI0=SIMP(statut="o", typ="R", max="**"),
        PSI1=SIMP(statut="o", typ="R", max="**"),
        PSI2=SIMP(statut="o", typ="R", max="**"),
        GAMMA=SIMP(statut="f", typ="R", defaut=1.5),
        GAMMA_EQU=SIMP(statut="f", typ="R", defaut=1.5),
        GAMMA_GEO=SIMP(statut="f", typ="R", defaut=1.3),
        # psi_2 in the seismic situation (EN 1998-2 4.1.2), PSI2 by default
        PSI2_SISMIQUE=SIMP(statut="f", typ="R", max="**"),
    ),
    # one accidental action per occurrence, its cases acting together
    ACCIDENTELLE=FACT(
        statut="f",
        max="**",
        NOM_CAS=SIMP(statut="o", typ="TXM", max="**", validators=NoRepeat()),
        # factor of the leading variable action: psi_1,1 or psi_2,1 (EN 1990 6.4.3.3)
        PSI_DOMINANTE=SIMP(statut="o", typ="TXM", into=("PSI1", "PSI2")),
    ),
    # one seismic action per occurrence, its cases acting together
    SISMIQUE=FACT(
        statut="f", max="**", NOM_CAS=SIMP(statut="o", typ="TXM", max="**", validators=NoRepeat())
    ),
    INCOMPATIBILITE=FACT(
        statut="f",
        max="**",
        fr=tr("Actions variables qui ne se combinent pas entre elles"),
        NOM_ACTION=SIMP(statut="o", typ="TXM", min=2, max="**", validators=NoRepeat()),
    ),
    SITUATION=SIMP(
        statut="f",
        typ="TXM",
        max="**",
        validators=NoRepeat(),
        into=(
            "ELU_FONDAMENTAL",
            "ELU_EQU",
            "ELU_GEO",
            "ELU_ACCIDENTEL",
            "ELU_SISMIQUE",
            "ELS_CARACTERISTIQUE",
            "ELS_FREQUENT",
            "ELS_QUASI_PERMANENT",
        ),
        defaut=("ELU_FONDAMENTAL", "ELS_CARACTERISTIQUE", "ELS_FREQUENT", "ELS_QUASI_PERMANENT"),
    ),
    EXPRESSION=SIMP(statut="f", typ="TXM", into=("6.10", "6.10a_b"), defaut="6.10"),
    b_xi=BLOC(
        condition="""equal_to("EXPRESSION", '6.10a_b')""", XI=SIMP(statut="f", typ="R", defaut=0.85)
    ),
    FORMAT=SIMP(
        statut="f", typ="TXM", into=("INTERVALLE", "POST_COMBINAISON"), defaut="INTERVALLE"
    ),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
