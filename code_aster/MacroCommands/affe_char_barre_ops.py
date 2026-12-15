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
"""AFFE_CHAR_BARRE: equivalent nodal loads of span loads.

CALC_CHAR_BARRE writes, in the rows TYPE='NODALE' of its table, the nodal
forces and moments (global axes) equivalent to the span loads of the beam
elements: the opposites of their exact fixed-end forces. The command applies
them as FORCE_NODALE, one group of nodes per loaded node (named
_BARRE_nnnnnn, added to the mesh). The equivalent nodal bimoments of the
POU_D_TGV elements (column BX, component GRX of the nodes), which FORCE_NODALE
has no component for, are applied as an assembled nodal vector (VECT_ASSE).
"""

from ..Cata.Syntax import _F
from ..CodeCommands import AFFE_CHAR_MECA, CREA_CHAMP
from ..Messages import UTMESS

_COMPONENTS = ("FX", "FY", "FZ", "MX", "MY", "MZ")
_DOFS = ("DX", "DY", "DZ", "DRX", "DRY", "DRZ", "GRX")
_counter = [0]


def _new_group(mesh, node):
    while True:
        _counter[0] += 1
        name = f"_BARRE_{_counter[0]:06d}"
        if not mesh.hasGroupOfNodes(name):
            break
    mesh.setGroupOfNodes(name, [node])
    return name


def affe_char_barre_ops(self, **args):
    """Execute the command."""
    model = args["MODELE"]
    mesh = model.getMesh()
    values = args["TABLE"].EXTR_TABLE().values()
    for para in ("TYPE", "NUME_NOEUD") + _COMPONENTS:
        if para not in values:
            UTMESS("F", "BARRE_20", valk=para)
    forces, bimoments = [], []
    for irow, kind in enumerate(values["TYPE"]):
        if kind is None or kind.strip() != "NODALE":
            continue
        comp = {cmp: values[cmp][irow] for cmp in _COMPONENTS}
        node = values["NUME_NOEUD"][irow] - 1
        group = _new_group(mesh, node)
        forces.append(_F(GROUP_NO=group, **comp))
        bx = values["BX"][irow] if "BX" in values else None
        if bx:
            bimoments.append(_F(GROUP_NO=group, NOM_CMP="GRX", VALE=bx))
    if not forces:
        UTMESS("F", "BARRE_21")
    keywords = {"FORCE_NODALE": forces}
    if bimoments:
        # every physical dof of the model is given (zero but the bimoments), so
        # that the field fills the numbering of the analysis
        zero = _F(TOUT="OUI", NOM_CMP=_DOFS, VALE=(0.0,) * len(_DOFS))
        keywords["VECT_ASSE"] = CREA_CHAMP(
            TYPE_CHAM="NOEU_DEPL_R", OPERATION="AFFE", MODELE=model, AFFE=[zero] + bimoments
        )
    return AFFE_CHAR_MECA(MODELE=model, INFO=args["INFO"], **keywords)
