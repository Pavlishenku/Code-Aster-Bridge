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
from .calc_trafic import C_CHARGE_TRAFIC, C_VEHICULE_TRAFIC


def calc_trafic_nl_prod(self, RESU_NL=None, **args):
    """Type of the results."""
    if args.get("__all__"):
        return ([table_sdaster], [None, evol_noli])
    if RESU_NL is not None:
        self.type_sdprod(RESU_NL, evol_noli)
    return table_sdaster


CALC_TRAFIC_NL = MACRO(
    nom="CALC_TRAFIC_NL",
    op=OPS("code_aster.MacroCommands.calc_trafic_nl_ops.calc_trafic_nl_ops"),
    sd_prod=calc_trafic_nl_prod,
    fr=tr(
        "Placement du trafic sur les lignes ou surfaces d'influence tangentes d'un état "
        "d'équilibre "
        "non linéaire, vérifié par calcul non linéaire et itéré sur la tangente de l'état "
        "chargé"
    ),
    reentrant="n",
    # equilibrium state under the permanent loads (STAT_NON_LINE)
    ETAT=FACT(
        statut="o", max=1, RESULTAT=SIMP(statut="o", typ=evol_noli), INST=SIMP(statut="f", typ="R")
    ),
    COMPORTEMENT=C_COMPORTEMENT("MECA_NON_LINE"),
    # loads of the state at their value in the state (no FONC_MULT): kept
    # constant while the traffic load is applied; a follower load (pressure)
    # enters the tangent stiffness and the nonlinear computations
    EXCIT=FACT(
        statut="o",
        max="**",
        CHARGE=SIMP(statut="o", typ=char_meca),
        TYPE_CHARGE=SIMP(statut="f", typ="TXM", defaut="FIXE_CSTE", into=("FIXE_CSTE", "SUIV")),
    ),
    CONVERGENCE=C_CONVERGENCE("STAT_NON_LINE"),
    # steps of the nonlinear computation of a placement
    NB_PAS=SIMP(statut="f", typ="I", defaut=5, val_min=1),
    # influence line on a path (ordered nodes, CALC_LIGNE_INFL) or influence
    # surface on a grid of nodes (CALC_SURF_INFL), and direction of the loads
    INFLUENCE=SIMP(statut="f", typ="TXM", defaut="LIGNE", into=("LIGNE", "SURFACE")),
    GROUP_NO=SIMP(statut="o", typ=grno),
    b_surface=BLOC(
        condition="""equal_to("INFLUENCE", "SURFACE")""",
        # transverse bounds of the carriageway (global Y), as in CALC_TRAFIC
        CHAUSSEE=SIMP(statut="f", typ="R", min=2, max=2),
    ),
    DIRECTION=SIMP(statut="f", typ="R", min=3, max=3, defaut=(0.0, 0.0, -1.0)),
    # effect whose extreme is sought
    EFFET=FACT(
        statut="o",
        max=1,
        NOM_CHAM=SIMP(statut="o", typ="TXM", into=("DEPL", "REAC_NODA", "EFGE_ELNO", "SIEF_ELGA")),
        NOM_CMP=SIMP(statut="o", typ="TXM"),
        b_noeud=BLOC(
            condition="""is_in("NOM_CHAM", ("DEPL", "REAC_NODA"))""",
            GROUP_NO=SIMP(statut="o", typ=grno),
        ),
        b_efge=BLOC(
            condition="""equal_to("NOM_CHAM", "EFGE_ELNO")""",
            GROUP_MA=SIMP(statut="o", typ=grma),
            GROUP_NO=SIMP(statut="o", typ=grno),
        ),
        b_sief=BLOC(
            condition="""equal_to("NOM_CHAM", "SIEF_ELGA")""",
            GROUP_MA=SIMP(statut="o", typ=grma),
            POINT=SIMP(statut="f", typ="I", defaut=1, val_min=1),
        ),
    ),
    EXTREMUM=SIMP(statut="f", typ="TXM", defaut="MAX", into=("MAX", "MIN")),
    # traffic loads, as in CALC_TRAFIC: each one is placed and checked on its
    # own iteration
    VEHICULE=C_VEHICULE_TRAFIC(),
    CHARGE=C_CHARGE_TRAFIC(),
    ITER_MAXI=SIMP(statut="f", typ="I", defaut=10, val_min=1),
    # relative tolerance on the nodal forces of two placements
    PRECISION=SIMP(statut="f", typ="R", defaut=1.0e-6, val_min=0.0),
    # nonlinear result of the most unfavourable retained placement of all the
    # loads
    RESU_NL=SIMP(statut="f", typ=CO),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
