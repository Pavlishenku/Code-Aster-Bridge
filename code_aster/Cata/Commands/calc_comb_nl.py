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

CALC_COMB_NL = MACRO(
    nom="CALC_COMB_NL",
    op=OPS("code_aster.MacroCommands.calc_comb_nl_ops.calc_comb_nl_ops"),
    sd_prod=table_sdaster,
    fr=tr(
        "Combinaisons d'actions calculées chacune en non linéaire (STAT_NON_LINE) et "
        "enveloppe d'un champ sur ces calculs, avec les composantes concomitantes"
    ),
    reentrant="n",
    MODELE=SIMP(statut="o", typ=modele_sdaster),
    CHAM_MATER=SIMP(statut="o", typ=cham_mater),
    CARA_ELEM=SIMP(statut="f", typ=cara_elem),
    # equilibrium state the combinations start from (CALC_PHASAGE or
    # STAT_NON_LINE result): NOM_CAS, the cases of TABLE_COEF the state
    # contains with the coefficient 1; each combination is computed from INST
    # (last instant by default) to INST + DUREE
    ETAT=FACT(
        statut="f",
        max=1,
        RESULTAT=SIMP(statut="o", typ=evol_noli),
        INST=SIMP(statut="f", typ="R"),
        NOM_CAS=SIMP(statut="f", typ="TXM", max="**", validators=NoRepeat()),
        DUREE=SIMP(statut="f", typ="R", defaut=1.0),
    ),
    # loads present in every combination with the coefficient 1 (supports,
    # imposed displacements; with ETAT, the loads of the state kept constant)
    EXCIT=FACT(
        statut="f",
        max="**",
        CHARGE=SIMP(statut="o", typ=(char_meca, char_cine_meca)),
        # follower load (pressure): only for a char_meca
        TYPE_CHARGE=SIMP(statut="f", typ="TXM", defaut="FIXE_CSTE", into=("FIXE_CSTE", "SUIV")),
    ),
    # explicit coefficients: CALC_COMB_EUROCODE with FORMAT="POST_COMBINAISON"
    TABLE_COEF=SIMP(statut="o", typ=table_sdaster),
    # combinations computed (default: all the rows of TABLE_COEF)
    NOM_COMB=SIMP(statut="f", typ="TXM", max="**", validators=NoRepeat()),
    # variable cases included only where they are unfavourable (EN 1990
    # 6.4.3.2): every combination is also computed without each subset of its
    # variable cases
    CAS_VARIABLE=SIMP(statut="f", typ="TXM", max="**", validators=NoRepeat()),
    # loads of each case of TABLE_COEF
    AFFE=FACT(
        statut="o",
        max="**",
        NOM_CAS=SIMP(statut="o", typ="TXM"),
        CHARGE=SIMP(statut="o", typ=char_meca, max="**", validators=NoRepeat()),
        # follower loads (pressure) of the case
        TYPE_CHARGE=SIMP(statut="f", typ="TXM", defaut="FIXE_CSTE", into=("FIXE_CSTE", "SUIV")),
    ),
    COMPORTEMENT=C_COMPORTEMENT("MECA_NON_LINE"),
    CONVERGENCE=C_CONVERGENCE("STAT_NON_LINE"),
    NEWTON=C_NEWTON(),
    # steps of each nonlinear computation, the loads growing from 0 to their
    # combined values
    NB_PAS=SIMP(statut="f", typ="I", defaut=10, val_min=1),
    # field whose envelope is computed (CALC_ENVELOPPE)
    NOM_CHAM=SIMP(
        statut="o",
        typ="TXM",
        into=("DEPL", "REAC_NODA", "SIEF_ELGA", "EFGE_ELNO", "SIEF_ELNO", "EFGE_NOEU"),
    ),
    NOM_CMP=SIMP(statut="f", typ="TXM", max="**", validators=NoRepeat()),
    GROUP_MA=SIMP(statut="f", typ=grma, max="**", validators=NoRepeat()),
    GROUP_NO=SIMP(statut="f", typ=grno, max="**", validators=NoRepeat()),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
