! --------------------------------------------------------------------
! Copyright (C) 2026 - Anas Hafid
! This file is part of a modified version of code_aster.
!
! code_aster is free software: you can redistribute it and/or modify
! it under the terms of the GNU General Public License as published by
! the Free Software Foundation, either version 3 of the License, or
! (at your option) any later version.
!
! code_aster is distributed in the hope that it will be useful,
! but WITHOUT ANY WARRANTY; without even the implied warranty of
! MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
! GNU General Public License for more details.
!
! You should have received a copy of the GNU General Public License
! along with code_aster.  If not, see <http://www.gnu.org/licenses/>.
! --------------------------------------------------------------------

subroutine op0025()
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_CONTRE_FLECHE
!
!     One pass of the fabrication camber: the result was computed on the
!     current fabrication geometry (its mesh, x); the target geometry
!     (MAILLAGE_CIBLE, x_t, same nodes) is the profile wanted under the
!     loads of the result. Each node of GROUP_NO is moved along the unit
!     direction e by the deviation of its deformed position:
!         x_new = x - ((x + u - x_t) . e) e,
!     i.e. the unit-gain fixed point c <- c - (z_deformed - z_target) on
!     the camber c = (x - x_t) . e. The other nodes are kept. The new
!     fabrication mesh is a copy of the mesh of the result.
!
!     For a linear analysis whose stiffness does not depend on the
!     geometry, one pass gives the camber; the geometry enters through the
!     slopes (second order) and a few passes converge. The maximal
!     deviation of the pass is printed.
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getres.h"
#include "asterc/r8prem.h"
#include "asterfort/cargeo.h"
#include "asterfort/cnocns.h"
#include "asterfort/copisd.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/getvid.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/rsexch.h"
#include "asterfort/rsorac.h"
#include "asterfort/titre.h"
#include "asterfort/utmess.h"
!
    character(len=8), parameter :: ndepl(3) = (/'DX      ', 'DY      ', 'DZ      '/)
    character(len=8) :: meshout, result, mesh, mesht, model, k8b
    character(len=16) :: concep, k16bid
    character(len=19) :: cham, cns
    character(len=24) :: grno
    integer(kind=8) :: nbret, ier, ibid, tord(1), nbord, iord, nbno, nbnot, ino, node, k
    integer(kind=8) :: ncmp, idp(3), iad, nmax
    real(kind=8) :: rbid, dirc(3), x(3), dev, devmax, u(3)
    complex(kind=8) :: cbid
    integer(kind=8), allocatable :: ordr(:)
    integer(kind=8), pointer :: gno(:) => null()
    real(kind=8), pointer :: coor(:) => null(), coort(:) => null(), nv(:) => null()
    character(len=8), pointer :: nc(:) => null()
    aster_logical, pointer :: nl(:) => null()
!
    call infmaj()
    call getres(meshout, concep, k16bid)
    call getvid(' ', 'RESULTAT', scal=result, nbret=nbret)
    call getvid(' ', 'MAILLAGE_CIBLE', scal=mesht, nbret=nbret)
    call getvtx(' ', 'GROUP_NO', scal=grno, nbret=nbret)
    call getvr8(' ', 'DIRECTION', nbval=3, vect=dirc, nbret=nbret)
    if (norm2(dirc) .le. r8prem()) call utmess('F', 'CONTREFLECHE_1')
    dirc = dirc/norm2(dirc)
    call dismoi('MODELE', result, 'RESULTAT', repk=model)
    call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
    k8b = ' '
    rbid = 0.d0
    cbid = dcmplx(0.d0, 0.d0)
!
! - Order: NUME_ORDRE, default the last one
!
    call rsorac(result, 'LONUTI', 0_8, rbid, k8b, cbid, rbid, k8b, tord, 1_8, ibid)
    nbord = tord(1)
    allocate (ordr(max(nbord, 1)))
    call rsorac(result, 'TOUT_ORDRE', 0_8, rbid, k8b, cbid, rbid, k8b, ordr, nbord, ibid)
    iord = maxval(ordr(1:nbord))
    call getvis(' ', 'NUME_ORDRE', scal=iord, nbret=nbret)
!
! - Nodes and target geometry
!
    call jeexin(jexnom(mesh//'.GROUPENO', grno), ier)
    if (ier .eq. 0) call utmess('F', 'CONTREFLECHE_2', nk=2, valk=(/grno(1:8), mesh/))
    call jelira(jexnom(mesh//'.GROUPENO', grno), 'LONUTI', nbno)
    call jeveuo(jexnom(mesh//'.GROUPENO', grno), 'L', vi=gno)
    call dismoi('NB_NO_MAILLA', mesht, 'MAILLAGE', repi=nbnot)
    call dismoi('NB_NO_MAILLA', mesh, 'MAILLAGE', repi=ibid)
    if (nbnot .ne. ibid) call utmess('F', 'CONTREFLECHE_3', nk=2, valk=(/mesht, mesh/), &
                                     ni=2, vali=(/nbnot, ibid/))
    call jeveuo(mesht//'.COORDO    .VALE', 'L', vr=coort)
!
! - Displacement
!
    call rsexch(' ', result, 'DEPL', iord, cham, ier)
    if (ier .ne. 0) call utmess('F', 'CONTREFLECHE_4', sk=result, si=iord)
    cns = '&&OP0025.DEPL'
    call cnocns(cham, 'V', cns)
    call jeveuo(cns//'.CNSC', 'L', vk8=nc)
    call jeveuo(cns//'.CNSV', 'L', vr=nv)
    call jeveuo(cns//'.CNSL', 'L', vl=nl)
    call jelira(cns//'.CNSC', 'LONMAX', ncmp)
    do k = 1, 3
        idp(k) = findloc(nc, ndepl(k), 1)
    end do
!
! - New fabrication mesh
!
    call copisd('MAILLAGE', 'G', mesh, meshout)
    call jeveuo(meshout//'.COORDO    .VALE', 'E', vr=coor)
    devmax = 0.d0
    nmax = 0
    do ino = 1, nbno
        node = gno(ino)
        u = 0.d0
        do k = 1, 3
            if (idp(k) .eq. 0) cycle
            iad = (node-1)*ncmp+idp(k)
            if (nl(iad)) u(k) = nv(iad)
        end do
        x = coor(3*(node-1)+1:3*node)
        dev = dot_product(x+u-coort(3*(node-1)+1:3*node), dirc)
        coor(3*(node-1)+1:3*node) = x-dev*dirc
        if (abs(dev) .ge. abs(devmax)) then
            devmax = dev
            nmax = node
        end if
    end do
    call detrsd('CHAM_NO_S', cns)
    call utmess('I', 'CONTREFLECHE_5', sk=int_to_char8(nmax), si=nbno, sr=devmax)
!
    call titre()
    call cargeo(meshout)
!
end subroutine op0025
