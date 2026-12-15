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

subroutine op0085()
!
    use barre_aster_module, only: bar_path_geo, bar_path_geom, bar_path_at
    use precont_module, only: prc_trace, prc_cubic
!
    implicit none
#include "asterf_types.h"
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/addGroupElem.h"
#include "asterfort/addGroupNode.h"
#include "asterfort/addGrpMa.h"
#include "asterfort/addGrpNo.h"
#include "asterfort/cargeo.h"
#include "asterfort/dismoi.h"
#include "asterfort/getvid.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/jecrec.h"
#include "asterfort/jecreo.h"
#include "asterfort/jedema.h"
#include "asterfort/jedupo.h"
#include "asterfort/jeecra.h"
#include "asterfort/jelira.h"
#include "asterfort/jemarq.h"
#include "asterfort/jenonu.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/jexnum.h"
#include "asterfort/utmess.h"
#include "asterfort/wkvect.h"
! ----------------------------------------------------------------------
!
!     DEFI_MAILLAGE_CABLE
!
!     Mesh of a prestressing tendon along an ordered path of beam
!     elements, from the trace of CALC_PRECONT_BARRE: eccentricities EY,
!     EZ given at abscissae of the path, in the local axes of the elements
!     (CARA_ELEM), interpolated by the cubics of prc_trace. The node at the
!     abscissa s of segment m of the path is
!       X(s) = X_m + r (X_m+1 - X_m) + ey(s) y_m + ez(s) z_m,
!     r = (s - s_m)/(s_m+1 - s_m), y_m and z_m the axes of the path on
!     the segment (bar_path_axes: those of the element, one of them
!     reversed for an element described against the path). On a curved
!     POU_COURBE cell, s is the arc abscissa and X(s) is the point of the
!     arc plus ey y(s) + ez z(s), the local axes of the arc at that point.
!     At a node of the path joining two segments, X is the mean of the
!     positions given by both (they differ only at a change of direction
!     of the path with an eccentricity).
!
!     Abscissae of the nodes: the nodes of the path (the tendon nodes then
!     face the beam nodes, where the rigid arms of DEFI_CABLE_BP are
!     exact), the points of the trace and NB_SUBD subdivisions of each
!     element. The result is a mesh of SEG2 cells with the group of
!     cells GROUP_MA_CABLE and the groups of the anchor nodes
!     GROUP_NO_ANCRAGE, to be superposed on the mesh of the structure by
!     ASSE_MAILLAGE.
!
! ----------------------------------------------------------------------
    character(len=8) :: mesh2, model, carael, mesh
    character(len=16) :: concep, k16bid
    character(len=24) :: grno, grma, granc(2), dimou
    character(len=4) :: docu
    integer(kind=8) :: nbret, nn, ns, np, ip, k, i, j, nsub, nb, m, jdim, jcoo, iad, ntgeo
    integer(kind=8) :: nseg2, jtyp, jcnx
    integer(kind=8), allocatable :: pno(:), pcel(:), lst(:)
    aster_logical, allocatable :: prev(:)
    logical, allocatable :: gv(:, :)
    real(kind=8) :: ltot, tol, x(3), xl(3), xr(3)
    real(kind=8), allocatable :: pabs(:), sp(:), ev(:, :), sl(:, :)
    real(kind=8), allocatable :: cf(:, :, :), sb(:)
    type(bar_path_geo) :: pg
    real(kind=8), pointer :: coor(:) => null()
!
    call jemarq()
    call infmaj()
    call getres(mesh2, concep, k16bid)
    call getvid(' ', 'MODELE', scal=model, nbret=nbret)
    call getvid(' ', 'CARA_ELEM', scal=carael, nbret=nbret)
    call getvtx(' ', 'GROUP_NO', scal=grno, nbret=nbret)
    call getvtx(' ', 'GROUP_MA_CABLE', scal=grma, nbret=nbret)
    call getvtx(' ', 'GROUP_NO_ANCRAGE', nbval=2, vect=granc, nbret=nbret)
    call getvis(' ', 'NB_SUBD', scal=nsub, nbret=nbret)
    call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
!
! - Path and local axes of its elements
!
    call bar_path_geom(model, carael, grno, pg)
    pno = pg%pno
    pcel = pg%pcel
    prev = pg%prev
    pabs = pg%pabs
    nn = size(pno)
    ns = nn-1
    ltot = pabs(nn)
    tol = 1.d-9*ltot
!
! - Trace
!
    call getfac('TRACE', np)
    allocate (sp(np), ev(np, 2), sl(np, 2), gv(np, 2), cf(4, max(np-1, 1), 2))
    do ip = 1, np
        call getvr8('TRACE', 'ABSC', iocc=ip, scal=sp(ip), nbret=nbret)
        call getvr8('TRACE', 'EY', iocc=ip, scal=ev(ip, 1), nbret=nbret)
        call getvr8('TRACE', 'EZ', iocc=ip, scal=ev(ip, 2), nbret=nbret)
        sl(ip, :) = 0.d0
        call getvr8('TRACE', 'PENTE_Y', iocc=ip, scal=sl(ip, 1), nbret=nbret)
        gv(ip, 1) = nbret .eq. 1
        call getvr8('TRACE', 'PENTE_Z', iocc=ip, scal=sl(ip, 2), nbret=nbret)
        gv(ip, 2) = nbret .eq. 1
        if (ip .gt. 1) then
            if (sp(ip) .le. sp(ip-1)+tol) call utmess('F', 'PRECONT_1', nr=2, &
                                                      valr=(/sp(ip-1), sp(ip)/))
        end if
    end do
    if (abs(sp(1)) .gt. 1.d-6*ltot .or. abs(sp(np)-ltot) .gt. 1.d-6*ltot) then
        call utmess('F', 'PRECONT_2', nr=3, valr=(/sp(1), sp(np), ltot/))
    end if
    sp(1) = 0.d0
    sp(np) = ltot
    do k = 1, 2
        call prc_trace(np, sp, ev(:, k), gv(:, k), sl(:, k), cf(:, :, k))
    end do
!
! - Abscissae of the nodes of the tendon
!
    allocate (sb(nn+np+ns*nsub))
    nb = 0
    do i = 1, nn
        call add_abscissa(pabs(i))
    end do
    do ip = 1, np
        call add_abscissa(sp(ip))
    end do
    do j = 1, ns
        do i = 1, nsub-1
            call add_abscissa(pabs(j)+(pabs(j+1)-pabs(j))*dble(i)/dble(nsub))
        end do
    end do
    call sort_abscissae()
!
! - Mesh: nodes, SEG2 cells, groups
!
    dimou = mesh2//'.DIME'
    call jedupo(mesh//'.DIME', 'G', dimou, .false._1)
    call jeveuo(dimou, 'E', jdim)
    zi(jdim-1+1) = nb
    zi(jdim-1+3) = nb-1
    call wkvect(mesh2//'.COORDO    .VALE', 'G V R', 3*nb, jcoo)
    call jelira(mesh//'.COORDO    .VALE', 'DOCU', cval=docu)
    call jeecra(mesh2//'.COORDO    .VALE', 'DOCU', cval=docu)
    do i = 1, nb
        m = segment_at(sb(i), -1_8)
        x = position(m, sb(i))
        if (abs(sb(i)-pabs(m+1)) .le. tol .and. m .lt. ns) then
            xl = x
            xr = position(m+1, sb(i))
            x = 0.5d0*(xl+xr)
        end if
        zr(jcoo+3*(i-1):jcoo+3*(i-1)+2) = x
    end do
    call jecreo(mesh2//'.COORDO    .DESC', 'G V I')
    call jeecra(mesh2//'.COORDO    .DESC', 'LONMAX', 3)
    call jeecra(mesh2//'.COORDO    .DESC', 'DOCU', cval='CHGO')
    call jeveuo(mesh2//'.COORDO    .DESC', 'E', iad)
    call jenonu(jexnom('&CATA.GD.NOMGD', 'GEOM_R'), ntgeo)
    zi(iad) = ntgeo
    zi(iad+1) = -3
    zi(iad+2) = 14
!
    call jenonu(jexnom('&CATA.TM.NOMTM', 'SEG2'), nseg2)
    call wkvect(mesh2//'.TYPMAIL', 'G V I', nb-1, jtyp)
    call jecrec(mesh2//'.CONNEX', 'G V I', 'NU', 'CONTIG', 'VARIABLE', nb-1)
    call jeecra(mesh2//'.CONNEX', 'LONT', 2*(nb-1))
    do i = 1, nb-1
        zi(jtyp-1+i) = nseg2
        call jeecra(jexnum(mesh2//'.CONNEX', i), 'LONMAX', 2)
        call jeveuo(jexnum(mesh2//'.CONNEX', i), 'E', jcnx)
        zi(jcnx) = i
        zi(jcnx+1) = i+1
    end do
!
    allocate (lst(nb-1))
    lst = [(i, i=1, nb-1)]
    call addGroupElem(mesh2, 1_8)
    call addGrpMa(mesh2, grma, lst, nb-1)
    call addGroupNode(mesh2, 2_8)
    call addGrpNo(mesh2, granc(1), [1_8], 1_8)
    call addGrpNo(mesh2, granc(2), [nb], 1_8)
    call cargeo(mesh2)
!
    call jedema()
!
contains
!
    subroutine add_abscissa(s)
        real(kind=8), intent(in) :: s
        nb = nb+1
        sb(nb) = s
    end subroutine add_abscissa
!
! sort the abscissae, merge those closer than tol
    subroutine sort_abscissae()
        integer(kind=8) :: a, b, n
        real(kind=8) :: w
        do a = 2, nb
            w = sb(a)
            b = a-1
            do while (b .ge. 1)
                if (sb(b) .le. w) exit
                sb(b+1) = sb(b)
                b = b-1
            end do
            sb(b+1) = w
        end do
        n = 1
        do a = 2, nb
            if (sb(a)-sb(n) .gt. tol) then
                n = n+1
                sb(n) = sb(a)
            end if
        end do
        nb = n
        sb(1) = 0.d0
        sb(nb) = ltot
    end subroutine sort_abscissae
!
! segment of the path at s, from the left (side -1) or the right (side 1)
    function segment_at(s, side) result(mm)
        real(kind=8), intent(in) :: s
        integer(kind=8), intent(in) :: side
        integer(kind=8) :: mm
        mm = 1
        do while (mm .lt. ns)
            if (side .lt. 0 .and. s .le. pabs(mm+1)+tol) exit
            if (side .gt. 0 .and. s .lt. pabs(mm+1)-tol) exit
            mm = mm+1
        end do
    end function segment_at
!
! eccentricity component kk at s
    function ecc(s, kk) result(e)
        real(kind=8), intent(in) :: s
        integer(kind=8), intent(in) :: kk
        real(kind=8) :: e, e1, e2
        integer(kind=8) :: q
        q = 1
        do while (q .lt. np-1)
            if (s .le. sp(q+1)) exit
            q = q+1
        end do
        call prc_cubic(cf(:, q, kk), s-sp(q), e, e1, e2)
    end function ecc
!
! position of the tendon at s seen from segment mm of the path
    function position(mm, s) result(xp)
        integer(kind=8), intent(in) :: mm
        real(kind=8), intent(in) :: s
        real(kind=8) :: xp(3), xa(3), ta(3), ya(3), za(3), oa(3)
        call bar_path_at(pg, mm, s, xa, ta, ya, za, oa)
        xp = xa+ecc(s, 1_8)*ya+ecc(s, 2_8)*za
    end function position
!
end subroutine op0085
