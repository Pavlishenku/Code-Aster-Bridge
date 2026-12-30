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


"""AFFE_CHAR_TRAFIC: the governing traffic arrangement as a load.

CALC_TRAFIC (DETAIL='OUI') writes, for each line, load and extremum, the
equivalent nodal forces of the governing arrangement at the abscissae of the
influence line (lever rule, exact hat-function integrals, COEF included).
With a line from CALC_LIGNE_INFL these abscissae are the nodes of the
running path: rank k of the table is the k-th node of GROUP_NO. The command
checks the abscissae (sums of chords) and applies the forces along
DIRECTION, one group of nodes per loaded node (named _TRAFIC_nnnnnn, added
to the mesh).

On an influence surface of CALC_SURF_INFL the rows also carry ORDONNEE: rank
k is the k-th node of the GROUP_NO of the surface, whose global X and Y are
checked against ABSC and ORDONNEE.

On a line given by a table (CALC_LIGNE_INFL, EFFET) the rows give the loads
at their real positions, without rank: they are applied inside the beams by
CALC_CHAR_BARRE (TRAFIC), not by this command.
"""

import math

from ..Cata.Syntax import _F
from ..CodeCommands import AFFE_CHAR_MECA
from ..Messages import UTMESS

_counter = [0]


def _new_group(mesh, nodes):
    while True:
        _counter[0] += 1
        name = "_TRAFIC_%06d" % _counter[0]
        if not mesh.hasGroupOfNodes(name):
            break
    mesh.setGroupOfNodes(name, nodes)
    return name


def affe_char_trafic_ops(self, **args):
    """Execute the command."""
    model = args["MODELE"]
    mesh = model.getMesh()
    values = args["TABLE"].EXTR_TABLE().values()
    if "EXTREMUM" not in values:
        UTMESS("F", "CHARTRAFIC_1")
    ordo = values.get("ORDONNEE", [None] * len(values["ABSC"]))
    rows = [
        (rank, absc, force, y)
        for lig, cha, ext, rank, absc, force, y in zip(
            values["LIGNE"],
            values["CHARGE"],
            values["EXTREMUM"],
            values.get("RANG", [None] * len(values["ABSC"])),
            values["ABSC"],
            values["FORCE"],
            ordo,
        )
        if ext is not None
        and lig.strip() == args["LIGNE"]
        and cha.strip() == args["CHARGE"]
        and ext.strip() == args["EXTREMUM"]
    ]
    if not rows:
        UTMESS("F", "CHARTRAFIC_2", valk=(args["LIGNE"], args["CHARGE"], args["EXTREMUM"]))
    if any(rank is None for rank, _, _, _ in rows):
        UTMESS("F", "CHARTRAFIC_5", valk=args["LIGNE"])

    nodes = mesh.getNodes(args["GROUP_NO"])
    coor = mesh.getCoordinates().getValues()
    absc = [0.0]
    for a, b in zip(nodes[:-1], nodes[1:]):
        absc.append(absc[-1] + math.dist(coor[3 * a : 3 * a + 3], coor[3 * b : 3 * b + 3]))
    tol = args["PRECISION"] * max(1.0, absc[-1])
    direc = args["DIRECTION"]
    norm = math.sqrt(sum(c * c for c in direc))
    total = {}
    for rank, x, force, y in rows:
        if y is None:
            if rank > len(nodes) or abs(absc[rank - 1] - x) > tol:
                UTMESS("F", "CHARTRAFIC_3", vali=rank, valr=x)
        else:
            ext = max(1.0, max(abs(c) for c in coor))
            if (
                rank > len(nodes)
                or abs(coor[3 * nodes[rank - 1]] - x) > args["PRECISION"] * ext
                or abs(coor[3 * nodes[rank - 1] + 1] - y) > args["PRECISION"] * ext
            ):
                UTMESS("F", "CHARTRAFIC_4", vali=rank, valr=(x, y))
        node = nodes[rank - 1]
        total[node] = total.get(node, 0.0) + force
    # one group per value of the force and not per node: adding a group rebuilds the
    # collection of the mesh, whose cost grows with the number of groups
    equal = {}
    for node, force in total.items():
        equal.setdefault("%.12e" % force, []).append(node)
    forces = [
        _F(
            GROUP_NO=_new_group(mesh, group),
            FX=total[group[0]] * direc[0] / norm,
            FY=total[group[0]] * direc[1] / norm,
            FZ=total[group[0]] * direc[2] / norm,
        )
        for group in equal.values()
    ]
    return AFFE_CHAR_MECA(MODELE=model, FORCE_NODALE=forces, INFO=args["INFO"])
