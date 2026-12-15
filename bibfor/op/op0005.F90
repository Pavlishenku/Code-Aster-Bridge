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

subroutine op0005()
    use barre_module
    use barre_aster_module
    use pco_aster_module, only: pco_curved
    use poutre_courbe_module, only: pco_elem, pco_init
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_CHAR_BARRE
!
!     Span loads on beam elements (POU_D_E, POU_D_T): concentrated forces
!     and moments at any abscissa, distributed ones (uniform, linear or
!     parabolic) on any interval, in the global axes, the local axes of
!     the elements or per unit projected length (PROJETE). The abscissa is
!     either the curvilinear abscissa along an ordered group of nodes (a
!     path made of beam elements, sum of the chords) or the relative
!     abscissa in each cell of a group of cells.
!
!     Each load is cut into pieces per element, expressed in the local
!     axes of the element (rows PONCT and REPARTIE of the table: cell,
!     local component, local abscissae, values) and its exact fixed-end
!     forces are computed (barre_module, Euler or Timoshenko as the
!     element). Their opposites, in the global axes and summed per node,
!     are the equivalent nodal loads (rows NODALE): applied as FORCE_NODALE
!     (AFFE_CHAR_BARRE) they give the exact nodal displacements, and
!     POST_BARRE adds the fixed-end solution back to the internal forces.
!
!     On curved beams POU_COURBE (SEG3 arcs) the abscissae are arc lengths
!     and the pieces keep the axes of their values (local axes of the arc
!     at each point, global, projected: column REPERE); the nodal loads are
!     the exact ones of the element.
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterc/r8prem.h"
#include "asterfort/dismoi.h"
#include "asterfort/getvid.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/jeexin.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jexnum.h"
#include "asterfort/utmess.h"
!
    character(len=2), parameter :: cmpnam(6) = (/'FX', 'FY', 'FZ', 'MX', 'MY', 'MZ'/)
!
    character(len=8) :: resu, model, carael, chmat, mesh
    character(len=16) :: concep, k16bid, motfac, repere
    character(len=24) :: grp
    integer(kind=8) :: nbret, iocc, nocc, ifac, k, j, ip, ic, nraw, nr, ier, ncel, icel
    real(kind=8) :: tol, v(3), val(6, 3), a, b, xl, ql(6, 3), e(3), fac
    aster_logical :: lpath, lany, lc1(1)
! raw pieces: cell, kind (1 point, 2 distributed), axes (1 global, 2 local,
! 3 projected), local abscissae, values of the 6 components at 3 points
    integer(kind=8), allocatable :: rcel(:), rkind(:), rrep(:)
    real(kind=8), allocatable :: rxa(:), rxb(:), rval(:, :, :)
! local rows
    integer(kind=8), allocatable :: lcel(:), lkind(:), lcmp(:), cells(:), lrep(:)
    aster_logical, allocatable :: lcur(:)
    integer(kind=8), parameter :: tabrep(3) = (/2, 1, 3/)
    real(kind=8), allocatable :: lxa(:), lxb(:), lq(:, :), pgl(:, :, :)
! path
    integer(kind=8), allocatable :: pno(:), pcel(:)
    aster_logical, allocatable :: prev(:)
    real(kind=8), allocatable :: pabs(:)
    integer(kind=8), pointer :: gma(:) => null(), cnx(:) => null()
    real(kind=8), pointer :: coor(:) => null()
! traffic arrangement: kind (1 force, 2 uniform), abscissae, value
    character(len=8) :: tabtra
    character(len=24) :: kli, kch, kex
    real(kind=8) :: dir(3)
    integer(kind=8), allocatable :: tkind(:)
    real(kind=8), allocatable :: ta(:), tb(:), tw(:)
!
    call infmaj()
    call getres(resu, concep, k16bid)
    call getvid(' ', 'MODELE', scal=model, nbret=nbret)
    call getvid(' ', 'CARA_ELEM', scal=carael, nbret=nbret)
    call getvid(' ', 'CHAM_MATER', scal=chmat, nbret=nbret)
    call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
!
    nraw = 0
    allocate (rcel(16), rkind(16), rrep(16), rxa(16), rxb(16), rval(6, 3, 16))
!
! - Loads: raw pieces per cell
!
    do ifac = 1, 2
        if (ifac .eq. 1) motfac = 'FORCE_PONCT'
        if (ifac .eq. 2) motfac = 'FORCE_REPARTIE'
        call getfac(motfac, nocc)
        do iocc = 1, nocc
            val = 0.d0
            lany = .false.
            do k = 1, 6
                call getvr8(motfac, cmpnam(k), iocc=iocc, nbval=3, vect=v, nbret=nbret)
                if (nbret .eq. 1) val(k, :) = v(1)
                if (nbret .eq. 2) val(k, :) = (/v(1), 0.5d0*(v(1)+v(2)), v(2)/)
                if (nbret .eq. 3) val(k, :) = v
                if (nbret .gt. 0) lany = .true.
            end do
            call getvtx(motfac, 'REPERE', iocc=iocc, scal=repere, nbret=nbret)
            ip = 1
            if (repere .eq. 'LOCAL') ip = 2
            if (repere .eq. 'PROJETE') ip = 3
            call getvtx(motfac, 'GROUP_NO', iocc=iocc, scal=grp, nbret=nbret)
            lpath = nbret .eq. 1
            if (lpath) then
                if (allocated(pno)) deallocate (pno, pcel, prev, pabs)
                call bar_path(model, grp, pno, pcel, prev, pabs)
                tol = 1.d-9*pabs(size(pabs))
                if (ifac .eq. 1) then
                    call getvr8(motfac, 'ABSC', iocc=iocc, scal=a, nbret=nbret)
                    call path_point(a, ip, val)
                else
                    a = 0.d0
                    b = pabs(size(pabs))
                    call getvr8(motfac, 'ABSC_DEBUT', iocc=iocc, scal=a, nbret=nbret)
                    call getvr8(motfac, 'ABSC_FIN', iocc=iocc, scal=b, nbret=nbret)
                    call path_dist(a, b, ip, val)
                end if
            else
                call getvtx(motfac, 'GROUP_MA', iocc=iocc, scal=grp, nbret=nbret)
                call jeexin(jexnom(mesh//'.GROUPEMA', grp), ier)
                if (ier .eq. 0) call utmess('F', 'BARRE_11', sk=grp)
                call jeveuo(jexnom(mesh//'.GROUPEMA', grp), 'L', vi=gma)
                if (ifac .eq. 1) then
                    call getvr8(motfac, 'ABSC_REL', iocc=iocc, scal=a, nbret=nbret)
                    b = a
                else
                    call getvr8(motfac, 'ABSC_REL_DEBUT', iocc=iocc, scal=a, nbret=nbret)
                    call getvr8(motfac, 'ABSC_REL_FIN', iocc=iocc, scal=b, nbret=nbret)
                end if
                if (a .lt. 0.d0 .or. b .gt. 1.d0 .or. (ifac .eq. 2 .and. b .le. a)) &
                    call utmess('F', 'BARRE_12', nr=2, valr=(/a, b/))
                do j = 1, size(gma)
                    call jeveuo(jexnum(mesh//'.CONNEX', gma(j)), 'L', vi=cnx)
                    xl = seglen(cnx(1), cnx(2))
                    call pco_curved(model, 1_8, gma(j:j), lc1)
                    if (lc1(1)) xl = arclen(gma(j))
                    call add_raw(gma(j), ifac, ip, a*xl, b*xl, val)
                end do
            end if
            if (.not. lany) call utmess('F', 'BARRE_9')
        end do
    end do
!
! - Governing traffic arrangement of CALC_TRAFIC (DETAIL='OUI') on a line
!   given by a table: forces and uniform loads at their real positions
!   along the path, in the direction DIRECTION
!
    call getfac('TRAFIC', nocc)
    do iocc = 1, nocc
        call getvid('TRAFIC', 'TABLE', iocc=iocc, scal=tabtra, nbret=nbret)
        call getvtx('TRAFIC', 'LIGNE', iocc=iocc, scal=kli, nbret=nbret)
        call getvtx('TRAFIC', 'CHARGE', iocc=iocc, scal=kch, nbret=nbret)
        call getvtx('TRAFIC', 'EXTREMUM', iocc=iocc, scal=kex, nbret=nbret)
        call getvr8('TRAFIC', 'DIRECTION', iocc=iocc, nbval=3, vect=dir, nbret=nbret)
        call getvr8('TRAFIC', 'COEF', iocc=iocc, scal=fac, nbret=nbret)
        call getvtx('TRAFIC', 'GROUP_NO', iocc=iocc, scal=grp, nbret=nbret)
        if (sqrt(sum(dir**2)) .le. 0.d0) call utmess('F', 'BARRE_9')
        dir = fac*dir/sqrt(sum(dir**2))
        if (allocated(pno)) deallocate (pno, pcel, prev, pabs)
        call bar_path(model, grp, pno, pcel, prev, pabs)
        tol = 1.d-9*pabs(size(pabs))
        call bar_traffic_rows(tabtra, kli, kch, kex, tkind, ta, tb, tw)
        if (size(tkind) .eq. 0) call utmess('F', 'BARRE_30', nk=3, valk=(/kli, kch, kex/))
        do j = 1, size(tkind)
            val = 0.d0
            do k = 1, 3
                val(k, :) = tw(j)*dir(k)
            end do
            if (tkind(j) .eq. 1) then
                call path_point(ta(j), 1_8, val)
            else
                call path_dist(ta(j), tb(j), 1_8, val)
            end if
        end do
        deallocate (tkind, ta, tb, tw)
    end do
!
! - Local axes of the loaded cells
!
    allocate (cells(max(nraw, 1)))
    ncel = 0
    do ic = 1, nraw
        if (any(cells(1:ncel) .eq. rcel(ic))) cycle
        ncel = ncel+1
        cells(ncel) = rcel(ic)
    end do
    allocate (pgl(3, 3, max(ncel, 1)), lcur(max(ncel, 1)))
    lcur = .false.
    if (ncel .gt. 0) call bar_elem_pgl(carael, ncel, cells(1:ncel), pgl)
    if (ncel .gt. 0) call pco_curved(model, ncel, cells(1:ncel), lcur(1:ncel))
!
! - Local rows: one per local component of each piece
!
    allocate (lcel(6*max(nraw, 1)), lkind(6*max(nraw, 1)), lcmp(6*max(nraw, 1)))
    allocate (lxa(6*max(nraw, 1)), lxb(6*max(nraw, 1)), lq(3, 6*max(nraw, 1)))
    allocate (lrep(6*max(nraw, 1)))
    nr = 0
    do ic = 1, nraw
        icel = findloc(cells(1:ncel), rcel(ic), 1)
        do j = 1, 3
            ql(:, j) = rval(:, j, ic)
! curved cells: values kept in their axes
            if (lcur(icel)) cycle
            if (rrep(ic) .eq. 2) cycle
            if (rrep(ic) .eq. 3) then
                e = pgl(1, :, icel)
                do k = 1, 3
                    fac = sqrt(max(0.d0, 1.d0-e(k)**2))
                    ql(k, j) = ql(k, j)*fac
                    ql(k+3, j) = ql(k+3, j)*fac
                end do
            end if
            ql(1:3, j) = matmul(pgl(:, :, icel), ql(1:3, j))
            ql(4:6, j) = matmul(pgl(:, :, icel), ql(4:6, j))
        end do
        do k = 1, 6
            if (maxval(abs(ql(k, :))) .le. r8prem()*maxval(abs(ql))) cycle
            nr = nr+1
            lcel(nr) = rcel(ic)
            lkind(nr) = rkind(ic)
            lcmp(nr) = k
            lxa(nr) = rxa(ic)
            lxb(nr) = rxb(ic)
            lq(:, nr) = ql(k, :)
            if (rkind(ic) .eq. 1) lq(2:3, nr) = 0.d0
            lrep(nr) = 1
            if (lcur(icel)) lrep(nr) = tabrep(rrep(ic))
        end do
    end do
!
! - Equivalent nodal loads and table
!
    call bar_load_table(resu, model, carael, chmat, nr, lcel(1:nr), lkind(1:nr), lcmp(1:nr), &
                        lxa(1:nr), lxb(1:nr), lq(:, 1:nr), lrep(1:nr))
!
contains
!
! arc length of the curved cell ma (SEG3)
    function arclen(ma) result(d)
        integer(kind=8), intent(in) :: ma
        real(kind=8) :: d, xyz(3, 3)
        integer(kind=8) :: kk, iret
        integer(kind=8), pointer :: cn(:) => null()
        type(pco_elem) :: el
        call jeveuo(jexnum(mesh//'.CONNEX', ma), 'L', vi=cn)
        do kk = 1, 3
            xyz(:, kk) = coor(3*(cn(kk)-1)+1:3*cn(kk))
        end do
        call pco_init(xyz, [0.d0, 0.d0, 0.d0], el, iret)
        if (iret .ne. 0) call utmess('F', 'POUTRECOURBE_1', sk=int_to_char8(ma))
        d = el%leng
    end function arclen
!
    function seglen(na, nb) result(d)
        integer(kind=8), intent(in) :: na, nb
        real(kind=8) :: d
        d = sqrt(sum((coor(3*(nb-1)+1:3*nb)-coor(3*(na-1)+1:3*na))**2))
    end function seglen
!
! Quadratic through (a, q1), ((a+b)/2, q2), (b, q3)
    function quad(a, b, q, s) result(r)
        real(kind=8), intent(in) :: a, b, q(3), s
        real(kind=8) :: r, t
        t = (s-a)/(b-a)
        r = q(1)*2.d0*(t-0.5d0)*(t-1.d0)-q(2)*4.d0*t*(t-1.d0)+q(3)*2.d0*t*(t-0.5d0)
    end function quad
!
! Force or moment values val at the curvilinear abscissa x of the path
    subroutine path_point(x, rep, vv)
        real(kind=8), intent(in) :: x, vv(6, 3)
        integer(kind=8), intent(in) :: rep
        integer(kind=8) :: jj
        real(kind=8) :: ll, s
        call check_absc(x)
        do jj = 1, size(pcel)
            if (x .le. pabs(jj+1)+tol) exit
        end do
        jj = min(jj, size(pcel))
        ll = pabs(jj+1)-pabs(jj)
        s = min(max(x-pabs(jj), 0.d0), ll)
        if (prev(jj)) s = ll-s
        call add_raw(pcel(jj), 1_8, rep, s, s, vv)
    end subroutine path_point
!
! Distributed values val (start, middle, end of [xa, xb], quadratic in the
! curvilinear abscissa) cut into pieces per element of the path
    subroutine path_dist(xa, xb, rep, vv)
        real(kind=8), intent(in) :: xa, xb, vv(6, 3)
        integer(kind=8), intent(in) :: rep
        integer(kind=8) :: jj, kk
        real(kind=8) :: ll, s1, s2, t, qq(6, 3)
        call check_absc(xa)
        call check_absc(xb)
        if (xb .le. xa+tol) call utmess('F', 'BARRE_10', nr=2, valr=(/xa, xb/))
        do jj = 1, size(pcel)
            s1 = max(xa, pabs(jj))
            s2 = min(xb, pabs(jj+1))
            if (s2 .le. s1+tol) cycle
            ll = pabs(jj+1)-pabs(jj)
            do kk = 1, 6
                qq(kk, 1) = quad(xa, xb, vv(kk, :), s1)
                qq(kk, 2) = quad(xa, xb, vv(kk, :), 0.5d0*(s1+s2))
                qq(kk, 3) = quad(xa, xb, vv(kk, :), s2)
            end do
            s1 = s1-pabs(jj)
            s2 = s2-pabs(jj)
            if (prev(jj)) then
                t = s1
                s1 = ll-s2
                s2 = ll-t
                qq = qq(:, 3:1:-1)
            end if
            call add_raw(pcel(jj), 2_8, rep, s1, s2, qq)
        end do
    end subroutine path_dist
!
    subroutine check_absc(x)
        real(kind=8), intent(in) :: x
        if (x .lt. -tol .or. x .gt. pabs(size(pabs))+tol) then
            call utmess('F', 'BARRE_13', nr=2, valr=(/x, pabs(size(pabs))/))
        end if
    end subroutine check_absc
!
    subroutine add_raw(cel, kind, rep, xa, xb, vv)
        integer(kind=8), intent(in) :: cel, kind, rep
        real(kind=8), intent(in) :: xa, xb, vv(6, 3)
        integer(kind=8), allocatable :: ti(:)
        real(kind=8), allocatable :: tr(:), t3(:, :, :)
        integer(kind=8) :: m
        if (nraw .eq. size(rcel)) then
            m = 2*nraw
            allocate (ti(m))
            ti(1:nraw) = rcel(1:nraw)
            call move_alloc(ti, rcel)
            allocate (ti(m))
            ti(1:nraw) = rkind(1:nraw)
            call move_alloc(ti, rkind)
            allocate (ti(m))
            ti(1:nraw) = rrep(1:nraw)
            call move_alloc(ti, rrep)
            allocate (tr(m))
            tr(1:nraw) = rxa(1:nraw)
            call move_alloc(tr, rxa)
            allocate (tr(m))
            tr(1:nraw) = rxb(1:nraw)
            call move_alloc(tr, rxb)
            allocate (t3(6, 3, m))
            t3(:, :, 1:nraw) = rval(:, :, 1:nraw)
            call move_alloc(t3, rval)
        end if
        nraw = nraw+1
        rcel(nraw) = cel
        rkind(nraw) = kind
        rrep(nraw) = rep
        rxa(nraw) = xa
        rxb(nraw) = xb
        rval(:, :, nraw) = vv
    end subroutine add_raw
!
!
end subroutine op0005
