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
"""AFFE_MATERIAU_ERNST: material field with Ernst's modulus on the stays.

The materials of AFFE are assigned first; then each cell of the table of
CALC_MODULE_ERNST receives a copy of its original material (the last
occurrence of AFFE covering it) in which only the Young modulus of ELAS is
replaced by E_TANG (or E_SECANT): the other elastic parameters and the
other behaviours (CABLE, ECRO_LINE, ...) are kept. The copy is assigned
through a group of one cell named _ERNST_nnnnnn (added to the mesh). Later
assignments override earlier ones, so the stays keep only their Ernst
material. A cell that no occurrence of AFFE covers receives an elastic
material with the Poisson ratio, density and dilatation coefficient of the
table.
"""

from ..Cata.Syntax import _F
from ..CodeCommands import AFFE_MATERIAU, DEFI_MATERIAU
from ..Messages import UTMESS
from ..Objects import Material

# real parameters of ELAS kept from the original material
_ELAS_PARA = (
    "NU",
    "RHO",
    "ALPHA",
    "AMOR_ALPHA",
    "AMOR_BETA",
    "AMOR_HYST",
    "K_DESSIC",
    "B_ENDOGE",
    "LONG_CARA",
    "COEF_AMOR",
)

_counter = [0]


def _new_group(mesh, cell):
    while True:
        _counter[0] += 1
        name = f"_ERNST_{_counter[0]:06d}"
        if not mesh.hasGroupOfCells(name):
            break
    mesh.setGroupOfCells(name, [cell])
    return name


def _original_material(mesh, affe, cell, cache):
    """Material of the last occurrence of AFFE covering the cell (0-based)."""
    found = None
    for occ in affe:
        if occ.get("TOUT") == "OUI":
            covered = True
        else:
            groups = occ["GROUP_MA"]
            if isinstance(groups, str):
                groups = (groups,)
            for grp in groups:
                if grp not in cache:
                    cache[grp] = set(mesh.getCells(grp))
            covered = any(cell in cache[grp] for grp in groups)
        if covered:
            found = occ["MATER"]
    if found is None:
        return None
    if not isinstance(found, (list, tuple)):
        found = (found,)
    if len(found) != 1:
        UTMESS("F", "ERNST_11", vali=(cell + 1, len(found)))
    return found[0]


def _ernst_copy(orig, young):
    """Copy of the material orig with the Young modulus young in ELAS."""
    if orig.getFunction("ELAS", "E") is not None:
        UTMESS("F", "ERNST_12", valk=orig.getName())
    elas = {"E": young}
    for para in _ELAS_PARA:
        try:
            elas[para] = orig.getValueReal("ELAS", para)
        except Exception:
            pass
    copy = Material(orig, ["ELAS"])
    return DEFI_MATERIAU(reuse=copy, MATER=copy, ELAS=_F(**elas))


def affe_materiau_ernst_ops(self, **args):
    """Execute the command."""
    mesh = args["MAILLAGE"]
    table = args["TABLE"]
    values = table.EXTR_TABLE().values()
    column = "E_TANG" if args["MODULE"] == "TANGENT" else "E_SECANT"
    for name in ("NUME_MAILLE", "NU", "RHO", "ALPHA", column):
        if name not in values:
            UTMESS("F", "ERNST_10", valk=(table.getName(), name))
    affe = [_F(**occ) for occ in args["AFFE"]]
    cache = {}
    for cell, young, nu, rho, alpha in zip(
        values["NUME_MAILLE"], values[column], values["NU"], values["RHO"], values["ALPHA"]
    ):
        orig = _original_material(mesh, args["AFFE"], cell - 1, cache)
        if orig is not None:
            mater = _ernst_copy(orig, young)
        else:
            elas = {"E": young, "NU": nu, "RHO": rho}
            if alpha:
                elas["ALPHA"] = alpha
            mater = DEFI_MATERIAU(ELAS=_F(**elas))
        affe.append(_F(GROUP_MA=_new_group(mesh, cell - 1), MATER=mater))
    return AFFE_MATERIAU(MAILLAGE=mesh, AFFE=affe, INFO=args["INFO"])
