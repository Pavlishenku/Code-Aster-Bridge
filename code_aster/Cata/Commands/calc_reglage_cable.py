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


def calc_reglage_cable_prod(self, TYPE_CALCUL, RESULTAT=None, **args):
    if args.get("__all__"):
        return table_sdaster
    if RESULTAT is not None:
        self.type_sdprod(RESULTAT, evol_noli if TYPE_CALCUL == "NON_LINEAIRE" else evol_elas)
    return table_sdaster


CALC_REGLAGE_CABLE = MACRO(
    nom="CALC_REGLAGE_CABLE",
    op=OPS("code_aster.MacroCommands.calc_reglage_cable_ops.calc_reglage_cable_ops"),
    sd_prod=calc_reglage_cable_prod,
    fr=tr(
        "Réglage de câbles, suspentes ou haubans par raccourcissements imposés "
        "(variation de température ou longueur à vide des éléments CABLE), linéaire "
        "ou non linéaire (Newton), avec bornes et inégalités"
    ),
    reentrant="n",
    MODELE=SIMP(statut="o", typ=modele_sdaster),
    CHAM_MATER=SIMP(statut="o", typ=cham_mater),
    CARA_ELEM=SIMP(statut="f", typ=cara_elem),
    EXCIT=FACT(
        statut="o",
        max="**",
        CHARGE=SIMP(statut="o", typ=(char_meca, char_cine_meca)),
        FONC_MULT=SIMP(statut="f", typ=(fonction_sdaster, nappe_sdaster, formule)),
    ),
    TYPE_CALCUL=SIMP(statut="f", typ="TXM", defaut="LINEAIRE", into=("LINEAIRE", "NON_LINEAIRE")),
    b_non_line=BLOC(
        condition="""equal_to("TYPE_CALCUL", 'NON_LINEAIRE')""",
        COMPORTEMENT=C_COMPORTEMENT("MECA_NON_LINE"),
        INCREMENT=C_INCREMENT(),
        NEWTON=C_NEWTON(),
        CONVERGENCE=C_CONVERGENCE("STAT_NON_LINE"),
        # shortening imposed by a temperature change, or exactly on the
        # unstressed length of CABLE elements (command variable EPSA)
        VARIABLE=SIMP(statut="f", typ="TXM", defaut="TEMP", into=("TEMP", "LONGUEUR_VIDE")),
        # shortening step of the finite-difference tangent columns
        PAS=SIMP(statut="f", typ="R", defaut=1.0e-4, val_min=0.0),
        ITER_MAXI=SIMP(statut="f", typ="I", defaut=10, val_min=1),
        RESI_RELA=SIMP(statut="f", typ="R", defaut=1.0e-6, val_min=0.0),
    ),
    # one unknown: the uniform shortening strain imposed on a group of elements
    INCONNUE=FACT(
        statut="o",
        max="**",
        GROUP_MA=SIMP(statut="o", typ=grma, validators=NoRepeat(), max="**"),
        NOM=SIMP(statut="f", typ="TXM", validators=LongStr(1, 24)),
        COUT=SIMP(statut="f", typ="R", defaut=0.0, val_min=0.0),
        # bounds of the shortening
        VALE_MIN=SIMP(statut="f", typ="R"),
        VALE_MAX=SIMP(statut="f", typ="R"),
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
    # tuned state (all shortenings applied)
    RESULTAT=SIMP(statut="f", typ=CO),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
