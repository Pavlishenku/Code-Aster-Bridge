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
"""AFFE_CHAR_LIAISON_BARRE: relations of detached beam ends.

CALC_LIAISON_BARRE writes the terms of the linear relations tying the ends of
beam cells detached by CREA_MAILLAGE / EXTR_BARRE to their original nodes
(end releases in the local axes of the cell, rigid end offsets). The command
applies them as LIAISON_DDL, one group of nodes per node involved (named
_BARRE_nnnnnn, added to the mesh).
"""

from ..Cata.Syntax import _F
from ..CodeCommands import AFFE_CHAR_MECA, CALC_LIAISON_BARRE

_counter = [0]


def _group(mesh, node, groups):
    if node not in groups:
        while True:
            _counter[0] += 1
            name = f"_BARRE_{_counter[0]:06d}"
            if not mesh.hasGroupOfNodes(name):
                break
        mesh.setGroupOfNodes(name, [node])
        groups[node] = name
    return groups[node]


def affe_char_liaison_barre_ops(self, **args):
    """Execute the command."""
    model = args["MODELE"]
    mesh = model.getMesh()
    tab = CALC_LIAISON_BARRE(
        MODELE=model,
        CARA_ELEM=args["CARA_ELEM"],
        EXTR_BARRE=args["EXTR_BARRE"],
        PRECISION=args["PRECISION"],
        INFO=args["INFO"],
    )
    values = tab.EXTR_TABLE().values()
    relations = {}
    for irel, node, ddl, coef in zip(
        values["NUME_RELATION"], values["NUME_NOEUD"], values["DDL"], values["COEF"]
    ):
        relations.setdefault(irel, []).append((node - 1, ddl.strip(), coef))
    groups = {}
    liaisons = [
        _F(
            GROUP_NO=[_group(mesh, node, groups) for node, _, _ in terms],
            DDL=[ddl for _, ddl, _ in terms],
            COEF_MULT=[coef for _, _, coef in terms],
            COEF_IMPO=0.0,
        )
        for _, terms in sorted(relations.items())
    ]
    return AFFE_CHAR_MECA(MODELE=model, LIAISON_DDL=liaisons, INFO=args["INFO"])
