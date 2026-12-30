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


def calc_phasage_prod(self, CONTRE_FLECHE=None, **args):
    if args.get("__all__"):
        return ([evol_noli], [None, table_sdaster])
    if CONTRE_FLECHE:
        self.type_sdprod(CONTRE_FLECHE["TABLE"], table_sdaster)
    return evol_noli


CALC_PHASAGE = MACRO(
    nom="CALC_PHASAGE",
    op=OPS("code_aster.MacroCommands.calc_phasage_ops.calc_phasage_ops"),
    sd_prod=calc_phasage_prod,
    fr=tr(
        "Calcul d'une structure construite par phases : activation sans contrainte "
        "d'éléments à leur âge, appuis ajoutés ou retirés, charges appliquées ou retirées, "
        "câbles mis en tension puis injectés, comportements différés"
    ),
    reentrant="n",
    # complete model, on which CHAM_MATER, CARA_ELEM, the loads and the result are defined
    MODELE=SIMP(statut="o", typ=modele_sdaster),
    CHAM_MATER=SIMP(statut="o", typ=cham_mater),
    CARA_ELEM=SIMP(statut="f", typ=cara_elem),
    COMPORTEMENT=C_COMPORTEMENT("MECA_NON_LINE"),
    INST_INIT=SIMP(statut="f", typ="R", defaut=0.0),
    PHASE=FACT(
        statut="o",
        max="**",
        NOM=SIMP(statut="o", typ="TXM"),
        # end of the phase; its changes apply at its start
        INST=SIMP(statut="o", typ="R"),
        # steps of the phase: NOMBRE equal steps, or the instants of LIST_INST in the phase
        NOMBRE=SIMP(statut="f", typ="I", defaut=1, val_min=1),
        LIST_INST=SIMP(statut="f", typ=listr8_sdaster),
        # elements removed in the phase (their forces are released into the structure)
        DESACTIVER=SIMP(statut="f", typ=grma, validators=NoRepeat(), max="**"),
        # supports removed in the phase, named by the GROUP_NO of their BLOQUER
        LIBERER=SIMP(statut="f", typ=grno, validators=NoRepeat(), max="**"),
        # loads of the complete model applied from the phase on, and loads removed
        CHARGE=SIMP(statut="f", typ=char_meca, validators=NoRepeat(), max="**"),
        RETIRER=SIMP(statut="f", typ=char_meca, validators=NoRepeat(), max="**"),
        # post-tensioned tendons stressed in the phase, their cells activated as BARRE:
        # until their injection they keep the tension of DEFI_CABLE_BP, without stiffness
        MISE_EN_TENSION=SIMP(statut="f", typ=cabl_precont, validators=NoRepeat(), max="**"),
        # tendons grouted at the start of the phase: bonded to the concrete from then on,
        # with the tension reached and the behaviour given to their cells
        INJECTION=SIMP(statut="f", typ=cabl_precont, validators=NoRepeat(), max="**"),
    ),
    # elements built in a phase (born without stress where their nodes are)
    ACTIVER=FACT(
        statut="f",
        max="**",
        # name of the phase (PHASE/NOM)
        PHASE=SIMP(statut="o", typ="TXM"),
        GROUP_MA=SIMP(statut="o", typ=grma, validators=NoRepeat(), max="**"),
        MODELISATION=SIMP(statut="o", typ="TXM"),
        # age of the material at the activation (BETON_FLUA_VIEIL): origin of its ages
        AGE=SIMP(statut="f", typ="R"),
        # position of the new nodes at the birth: where the design puts them, or on
        # the tangent of the structure at the node they are attached to
        POSE=SIMP(statut="f", typ="TXM", defaut="PROJET", into=("PROJET", "TANGENTE")),
    ),
    # supports added in a phase: the components given are blocked from the phase on,
    # their value being the displacement imposed during the phase (0: held where they are)
    BLOQUER=FACT(
        statut="f",
        max="**",
        # name of the phase (PHASE/NOM)
        PHASE=SIMP(statut="o", typ="TXM"),
        GROUP_NO=SIMP(statut="o", typ=grno, validators=NoRepeat(), max="**"),
        regles=(AU_MOINS_UN("DX", "DY", "DZ", "DRX", "DRY", "DRZ", "GRX"),),
        DX=SIMP(statut="f", typ="R"),
        DY=SIMP(statut="f", typ="R"),
        DZ=SIMP(statut="f", typ="R"),
        DRX=SIMP(statut="f", typ="R"),
        DRY=SIMP(statut="f", typ="R"),
        DRZ=SIMP(statut="f", typ="R"),
        GRX=SIMP(statut="f", typ="R"),
    ),
    # fabrication camber: opposite of the displacement of each node from its pose
    CONTRE_FLECHE=FACT(
        statut="f",
        TABLE=SIMP(statut="o", typ=CO),
        # instant of the final state (default: the last one)
        INST=SIMP(statut="f", typ="R"),
        GROUP_NO=SIMP(statut="f", typ=grno, validators=NoRepeat(), max="**"),
    ),
    NEWTON=C_NEWTON(),
    CONVERGENCE=C_CONVERGENCE("STAT_NON_LINE"),
    SOLVEUR=C_SOLVEUR("STAT_NON_LINE"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
