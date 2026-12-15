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

subroutine op0083()
    use barre_aster_module
    use precont_module
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_PRECONT_BARRE
!
!     Prestressing tendon along an ordered path of beam elements (from
!     anchor 1 to anchor 2), its eccentricities EY, EZ given in the local
!     axes of the path (bar_path_axes: those of the elements, one of y
!     and z reversed with x for an element described against the path, so
!     that a constant eccentricity stays on the same side); precont_module
!     for the trace:
!
!     - tension after friction P(s) = P0 exp(-(f theta(s) + phi s)) from
!       each active anchor (the larger one when both are active), theta
!       the cumulated angle swept by the tangent of the tendon in space;
!     - anchorage draw-in of each active anchor, start then end;
!     - equivalent loads on the concrete, element by element, in local
!       axes. With H = P / sqrt(1 + ey'**2 + ez'**2) the component of the
!       tension along the element (x local) and F = H (1, ey', ez') the
!       force of the tendon, ' = d/dx, the concrete receives
!         at the start of the element   F and the moment (T, ez H, -ey H),
!         at its end                   -F and the opposite moment,
!         at a kink of the trace        the jump of F and its moment,
!         along the element             the force dF/dx and the moment
!                                       (T', ez H', -ey H'),
!       with T = H (ey ez' - ez ey'). H is linear between the abscissae of
!       the tendon (nodes, trace points, inflection points, NB_SUBD
!       subdivisions of each element, draw-in lengths), so that the
!       forces are quadratic there and given exactly; the moments
!       (cubic or more) are given by parabolas with the exact end values
!       and integral. The concrete then carries N = -H, VY = -H ey',
!       VZ = -H ez', MFY = -H ez, MFZ = H ey, MT = -T exactly at these
!       abscissae of an isostatic structure.
!
!     With TABLE_TENSION, the tension is that of the rows CABLE of a table
!     (CALC_PERTES_PRECONT: tension after losses), linear between them.
!
!     On a curved POU_COURBE cell (arc abscissa s, local axes t, y, z of
!     the arc at each point, turning at the rate om along the path), the
!     tendon is r(s) = X(s) + e(s), e = ey y + ez z, its tangent r'/|r'|
!     with r' = t + ey' y + ez' z + om x e, and its force F = P r'/|r'|. The
!     concrete receives along the cell the force dF/ds and the moment
!     e x dF/ds, and at the abscissae of the tendon the jump of F and its
!     moment e x F. On each interval between these abscissae the loads are
!     given in the local axes of the arc by parabolas through their exact
!     values at both ends, whose middle values make the resultant force
!     F(b) - F(a) and moment about X(b), e(b) x F(b) - (r(a) - X(b)) x F(a),
!     exact: the concrete then carries the exact internal forces -F and
!     -e x F at these abscissae of an isostatic structure.
!
!     The loads are written as by CALC_CHAR_BARRE (rows PONCT, REPARTIE
!     and NODALE, for AFFE_CHAR_BARRE and POST_BARRE), followed by a row
!     CABLE per abscissa of the tendon (eccentricities, angle, tension
!     after friction and final tension).
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/getvid.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/utmess.h"
!
    integer(kind=8), parameter :: ncab = 7
    character(len=16), parameter :: nomcab(ncab) = (/ &
                                    'TYPE            ', 'ABSC            ', &
                                    'EY              ', 'EZ              ', &
                                    'ALPHA           ', 'TENSION_FROT    ', &
                                    'TENSION         '/)
    character(len=3), parameter :: typcab(ncab) = (/'K8 ', 'R  ', 'R  ', 'R  ', 'R  ', &
                                                    'R  ', 'R  '/)
!
    character(len=8) :: resu, model, carael, chmat, anchor(2), vk(1), tabt
    character(len=16) :: concep, k16bid
    character(len=24) :: grno
    integer(kind=8) :: nbret, np, ip, nsub, nn, ns, nb, nx, k, j, i, ier, nr, ia, ib, vint(1)
    real(kind=8) :: p0, frc, frl, recul, ep, ap, ltot, tol, lam, t, vreal(6), x
    real(kind=8) :: ta(3), tb(3)
    complex(kind=8) :: vc(1)
    logical :: active(2)
    integer(kind=8), allocatable :: pno(:), pcel(:), rcel(:), rkind(:), rcmp(:)
    aster_logical, allocatable :: prev(:)
    real(kind=8), allocatable :: pabs(:), sp(:), ev(:, :), sl(:, :), cf(:, :, :), pgl(:, :, :)
    real(kind=8), allocatable :: sb(:), thl(:), thr(:), pfl(:), pfr(:), xe(:), pe(:), xs(:)
    real(kind=8), allocatable :: psl(:), psr(:), rxa(:), rxb(:), rq(:, :)
    logical, allocatable :: gv(:, :)
    logical :: ltab
    type(bar_path_geo) :: pg
    integer(kind=8) :: ntt
    real(kind=8), allocatable :: ttx(:), ttp(:), sy(:), sz(:)
!
    call infmaj()
    call getres(resu, concep, k16bid)
    call getvid(' ', 'MODELE', scal=model, nbret=nbret)
    call getvid(' ', 'CARA_ELEM', scal=carael, nbret=nbret)
    call getvid(' ', 'CHAM_MATER', scal=chmat, nbret=nbret)
    call getvtx(' ', 'GROUP_NO', scal=grno, nbret=nbret)
    p0 = 0.d0
    frc = 0.d0
    frl = 0.d0
    anchor = 'PASSIF'
    call getvr8(' ', 'TENSION_INIT', scal=p0, nbret=nbret)
    call getvtx(' ', 'TYPE_ANCRAGE', nbval=2, vect=anchor, nbret=nbret)
    call getvr8(' ', 'FROT_COURB', scal=frc, nbret=nbret)
    call getvr8(' ', 'FROT_LINE', scal=frl, nbret=nbret)
    call getvid(' ', 'TABLE_TENSION', scal=tabt, nbret=nbret)
    ltab = nbret .eq. 1
    recul = 0.d0
    ep = 0.d0
    ap = 0.d0
    call getvr8(' ', 'RECUL_ANCRAGE', scal=recul, nbret=nbret)
    call getvr8(' ', 'MODULE_CABLE', scal=ep, nbret=nbret)
    call getvr8(' ', 'AIRE_CABLE', scal=ap, nbret=nbret)
    call getvis(' ', 'NB_SUBD', scal=nsub, nbret=nbret)
    active = anchor .eq. 'ACTIF'
    if (.not. ltab .and. .not. any(active)) call utmess('F', 'PRECONT_3')
!
! - Path and local axes of its elements
!
    call bar_path_geom(model, carael, grno, pg)
    pno = pg%pno
    pcel = pg%pcel
    prev = pg%prev
    pabs = pg%pabs
    pgl = pg%pgl
    sy = pg%sy
    sz = pg%sz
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
! - Abscissae of the tendon: nodes, trace points, inflections, subdivisions
!
    ntt = 0
    if (ltab) call read_tension()
    allocate (sb(nn+np+2*np+ns*nsub+ntt))
    nb = 0
    do i = 1, ntt
        call add_abscissa(ttx(i))
    end do
    do i = 1, nn
        call add_abscissa(pabs(i))
    end do
    do ip = 1, np
        call add_abscissa(sp(ip))
    end do
    do ip = 1, np-1
        do k = 1, 2
            t = prc_inflection(cf(:, ip, k), sp(ip+1)-sp(ip))
            if (t .gt. 0.d0) call add_abscissa(sp(ip)+t)
        end do
    end do
    do j = 1, ns
        do i = 1, nsub-1
            call add_abscissa(pabs(j)+(pabs(j+1)-pabs(j))*dble(i)/dble(nsub))
        end do
    end do
    call sort_abscissae()
!
! - Cumulated angle and tension after friction, left and right limits
!   (they differ at a kink of the tendon)
!
    allocate (thl(nb), thr(nb), pfl(nb), pfr(nb))
    thl(1) = 0.d0
    thr(1) = 0.d0
    do i = 1, nb-1
        call tangent(sb(i), 1_8, ta)
        call tangent(sb(i+1), -1_8, tb)
        thl(i+1) = thr(i)+angle(ta, tb)
        call tangent(sb(i+1), 1_8, ta)
        thr(i+1) = thl(i+1)+angle(tb, ta)
    end do
    pfl = 0.d0
    pfr = 0.d0
    if (ltab) then
        do i = 1, nb
            call tension_at(sb(i), pfl(i), pfr(i))
        end do
    end if
    if (active(1)) then
        pfl = max(pfl, p0*exp(-(frc*thl+frl*sb(1:nb))))
        pfr = max(pfr, p0*exp(-(frc*thr+frl*sb(1:nb))))
    end if
    if (active(2)) then
        pfl = max(pfl, p0*exp(-(frc*(thr(nb)-thl)+frl*(ltot-sb(1:nb)))))
        pfr = max(pfr, p0*exp(-(frc*(thr(nb)-thr)+frl*(ltot-sb(1:nb)))))
    end if
!
! - Draw-in, on the list of the right limit at s_i and the left limit at
!   s_i+1 of each interval
!
    allocate (xe(2*nb-2), pe(2*nb-2))
    do i = 1, nb-1
        xe(2*i-1) = sb(i)
        pe(2*i-1) = pfr(i)
        xe(2*i) = sb(i+1)
        pe(2*i) = pfl(i+1)
    end do
    do ia = 1, 2
        if (ltab .or. .not. active(ia) .or. recul .le. 0.d0) cycle
        call prc_drawin(xe, pe, recul*ep*ap, ia .eq. 1, lam, ier)
        if (ier .eq. 1) call utmess('F', 'PRECONT_4', si=ia)
        if (ier .eq. 2) call utmess('F', 'PRECONT_5', si=ia)
    end do
! back to distinct abscissae with left and right limits
    allocate (xs(size(xe)), psl(size(xe)), psr(size(xe)))
    nx = 0
    do i = 1, size(xe)
        if (nx .gt. 0) then
            if (xe(i) .le. xs(nx)+tol) then
                psr(nx) = pe(i)
                cycle
            end if
        end if
        nx = nx+1
        xs(nx) = xe(i)
        psl(nx) = pe(i)
        psr(nx) = pe(i)
    end do
!
! - Equivalent loads, element by element
!
    allocate (rcel(16), rkind(16), rcmp(16), rxa(16), rxb(16), rq(3, 16))
    nr = 0
    do j = 1, ns
        ia = 0
        ib = 0
        do i = 1, nx
            if (xs(i) .ge. pabs(j)-tol .and. ia .eq. 0) ia = i
            if (xs(i) .le. pabs(j+1)+tol) ib = i
        end do
        if (pg%lcur(j)) then
            call curved_loads(j, ia, ib)
        else
            call element_loads(j, ia, ib)
        end if
    end do
    call bar_load_table(resu, model, carael, chmat, nr, rcel(1:nr), rkind(1:nr), rcmp(1:nr), &
                        rxa(1:nr), rxb(1:nr), rq(:, 1:nr))
!
! - Rows CABLE: one per abscissa, two at a jump of the tension (left
!   then right limit)
!
    call tbajpa(resu, ncab-1, nomcab(2:ncab), typcab(2:ncab))
    do i = 1, nx
        do k = -1, 1, 2
            if (k .eq. -1 .and. i .eq. 1) cycle
            if (k .eq. 1 .and. i .eq. nx) cycle
            if (k .eq. 1 .and. i .gt. 1 .and. psr(i) .eq. psl(i)) cycle
            x = xs(i)
            vk(1) = 'CABLE'
            vreal(1) = x
            call trace_at(x, k, 1_8, vreal(2), ta(1), ta(2))
            call trace_at(x, k, 2_8, vreal(3), ta(1), ta(2))
            call friction_at(x, k, vreal(4), vreal(5))
            vreal(6) = psr(i)
            if (k .lt. 0) vreal(6) = psl(i)
            call tbajli(resu, ncab, nomcab, vint, vreal, vc, vk, 0_8)
        end do
    end do
!
!
contains
!
! tension imposed by the rows CABLE of TABLE_TENSION (columns ABSC and
! TENSION, a repeated abscissa for a jump)
    subroutine read_tension()
        integer(kind=8) :: m
        call bar_table_rows(tabt, 'CABLE', 'ABSC', ttx)
        call bar_table_rows(tabt, 'CABLE', 'TENSION', ttp)
        ntt = size(ttx)
        if (ntt .lt. 2) call utmess('F', 'PRECONT_6', sk=tabt)
        do m = 2, ntt
            if (ttx(m) .lt. ttx(m-1)-tol) call utmess('F', 'PRECONT_8', sk=tabt)
        end do
        if (abs(ttx(1)) .gt. 1.d-6*ltot .or. abs(ttx(ntt)-ltot) .gt. 1.d-6*ltot) &
            call utmess('F', 'PRECONT_8', sk=tabt)
        p0 = maxval(abs(ttp))
    end subroutine read_tension
!
! left and right tension of TABLE_TENSION at s, linear between its rows
    subroutine tension_at(s, pl, pr)
        real(kind=8), intent(in) :: s
        real(kind=8), intent(out) :: pl, pr
        integer(kind=8) :: m, ma, mb
        ma = 0
        mb = 0
        do m = 1, ntt
            if (abs(ttx(m)-s) .le. tol) then
                if (ma .eq. 0) ma = m
                mb = m
            end if
        end do
        if (ma .gt. 0) then
            pl = ttp(ma)
            pr = ttp(mb)
            return
        end if
        do m = 1, ntt-1
            if (ttx(m) .lt. s .and. s .lt. ttx(m+1)) exit
        end do
        pl = ttp(m)+(ttp(m+1)-ttp(m))*(s-ttx(m))/(ttx(m+1)-ttx(m))
        pr = pl
    end subroutine tension_at
!
    subroutine add_abscissa(s)
        real(kind=8), intent(in) :: s
        nb = nb+1
        sb(nb) = min(max(s, 0.d0), ltot)
    end subroutine add_abscissa
!
! sort and merge abscissae closer than tol (nodes and trace points kept)
    subroutine sort_abscissae()
        integer(kind=8) :: a, b, m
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
        m = 1
        do a = 2, nb
            if (sb(a) .gt. sb(m)+tol) then
                m = m+1
                sb(m) = sb(a)
            end if
        end do
        sb(1) = 0.d0
        sb(m) = ltot
        nb = m
    end subroutine sort_abscissae
!
! eccentricity component k and its first and second s-derivatives at s,
! limit from the left (side -1) or from the right (side 1)
    subroutine trace_at(s, side, k, e, e1, e2)
        real(kind=8), intent(in) :: s
        integer(kind=8), intent(in) :: side, k
        real(kind=8), intent(out) :: e, e1, e2
        integer(kind=8) :: m
        m = 1
        do while (m .lt. np-1)
            if (side .lt. 0 .and. s .le. sp(m+1)+tol) exit
            if (side .gt. 0 .and. s .lt. sp(m+1)-tol) exit
            m = m+1
        end do
        call prc_cubic(cf(:, m, k), s-sp(m), e, e1, e2)
    end subroutine trace_at
!
! segment of the path at s, from the left (side -1) or the right (side 1)
    function segment_at(s, side) result(m)
        real(kind=8), intent(in) :: s
        integer(kind=8), intent(in) :: side
        integer(kind=8) :: m
        m = 1
        do while (m .lt. ns)
            if (side .lt. 0 .and. s .le. pabs(m+1)+tol) exit
            if (side .gt. 0 .and. s .lt. pabs(m+1)-tol) exit
            m = m+1
        end do
    end function segment_at
!
! unit tangent of the tendon in global axes
    subroutine tangent(s, side, tg)
        real(kind=8), intent(in) :: s
        integer(kind=8), intent(in) :: side
        real(kind=8), intent(out) :: tg(3)
        real(kind=8) :: ey, ey1, ey2, ez, ez1, ez2, xa(3), t(3), y(3), z(3), om(3)
        integer(kind=8) :: m
        m = segment_at(s, side)
        call trace_at(s, side, 1_8, ey, ey1, ey2)
        call trace_at(s, side, 2_8, ez, ez1, ez2)
        call bar_path_at(pg, m, s, xa, t, y, z, om)
        tg = t+ey1*y+ez1*z+cross3(om, ey*y+ez*z)
        tg = tg/sqrt(sum(tg**2))
    end subroutine tangent
!
    function angle(a, b) result(r)
        real(kind=8), intent(in) :: a(3), b(3)
        real(kind=8) :: r, c(3)
        c(1) = a(2)*b(3)-a(3)*b(2)
        c(2) = a(3)*b(1)-a(1)*b(3)
        c(3) = a(1)*b(2)-a(2)*b(1)
        r = atan2(sqrt(sum(c**2)), sum(a*b))
    end function angle
!
! angle and tension after friction at s (limit side), linear between the
! abscissae sb
    subroutine friction_at(s, side, tt, pp)
        real(kind=8), intent(in) :: s
        integer(kind=8), intent(in) :: side
        real(kind=8), intent(out) :: tt, pp
        integer(kind=8) :: m
        real(kind=8) :: r
        do m = 1, nb
            if (abs(s-sb(m)) .le. tol) then
                tt = thr(m)
                pp = pfr(m)
                if (side .lt. 0) tt = thl(m)
                if (side .lt. 0) pp = pfl(m)
                return
            end if
        end do
        m = 1
        do while (m .lt. nb-1)
            if (s .le. sb(m+1)) exit
            m = m+1
        end do
        r = (s-sb(m))/(sb(m+1)-sb(m))
        tt = thr(m)+r*(thl(m+1)-thr(m))
        pp = pfr(m)+r*(pfl(m+1)-pfr(m))
    end subroutine friction_at
!
! state in the local axes of segment m at s: local abscissa, H, the
! eccentricities and their x-derivatives (limit side in the s sense)
    subroutine local_state(m, s, pp, side, st)
        integer(kind=8), intent(in) :: m, side
        real(kind=8), intent(in) :: s, pp
        real(kind=8), intent(out) :: st(8)
        real(kind=8) :: ey, ey1, ey2, ez, ez1, ez2, sg
        call trace_at(s, side, 1_8, ey, ey1, ey2)
        call trace_at(s, side, 2_8, ez, ez1, ez2)
        sg = 1.d0
        if (prev(m)) sg = -1.d0
        st(1) = s-pabs(m)
        if (prev(m)) st(1) = pabs(m+1)-s
        st(2) = pp/sqrt(1.d0+ey1**2+ez1**2)
        st(3) = sy(m)*ey
        st(4) = sz(m)*ez
        st(5) = sg*sy(m)*ey1
        st(6) = sg*sz(m)*ez1
        st(7) = sy(m)*ey2
        st(8) = sz(m)*ez2
    end subroutine local_state
!
! loads of segment m between the tendon abscissae ia..ib
    subroutine element_loads(m, i1, i2)
        integer(kind=8), intent(in) :: m, i1, i2
        integer(kind=8) :: i, sa, sb2
        real(kind=8) :: a(8), b(8), c(8), hp, q(3), fa(6), fb(6), fl(6), fr(6), sm, scale
        integer(kind=8) :: cel
        cel = pcel(m)
        scale = 1.d-14*p0*max(1.d0, ltot)
        do i = i1, i2-1
! a, b: ends of the interval in increasing local x (limits inside it)
            sa = 1
            sb2 = -1
            call local_state(m, xs(i), psr(i), sa, a)
            call local_state(m, xs(i+1), psl(i+1), sb2, b)
            if (prev(m)) then
                c = a
                a = b
                b = c
            end if
            sm = 0.5d0*(xs(i)+xs(i+1))
            call local_state(m, sm, 0.5d0*(psr(i)+psl(i+1)), 1_8, c)
            c(2) = 0.5d0*(a(2)+b(2))
            hp = (b(2)-a(2))/(b(1)-a(1))
            q = hp
            call add_row(cel, 2_8, 1_8, a(1), b(1), q, scale)
            q = (/dfy(a, hp, 5, 7), dfy(c, hp, 5, 7), dfy(b, hp, 5, 7)/)
            call add_row(cel, 2_8, 2_8, a(1), b(1), q, scale)
            q = (/dfy(a, hp, 6, 8), dfy(c, hp, 6, 8), dfy(b, hp, 6, 8)/)
            call add_row(cel, 2_8, 3_8, a(1), b(1), q, scale)
            q(1) = dtor(a, hp)
            q(3) = dtor(b, hp)
            q(2) = (6.d0*(tor(b)-tor(a))/(b(1)-a(1))-q(1)-q(3))/4.d0
            call add_row(cel, 2_8, 4_8, a(1), b(1), q, scale)
            q = (/a(4)*hp, c(4)*hp, b(4)*hp/)
            call add_row(cel, 2_8, 5_8, a(1), b(1), q, scale)
            q = (/-a(3)*hp, -c(3)*hp, -b(3)*hp/)
            call add_row(cel, 2_8, 6_8, a(1), b(1), q, scale)
        end do
! concentrated: element ends and jumps at the interior abscissae
        do i = i1, i2
            fl = 0.d0
            fr = 0.d0
            if (i .gt. i1) then
                call local_state(m, xs(i), psl(i), -1_8, a)
                fl = force(a)
            end if
            if (i .lt. i2) then
                call local_state(m, xs(i), psr(i), 1_8, a)
                fr = force(a)
            end if
            if (prev(m)) then
                fa = fl
                fl = fr
                fr = fa
            end if
! jump of the force in increasing local x (concrete receives F(x+) - F(x-))
            fb = fr-fl
            do sa = 1, 6
                q = (/fb(sa), 0.d0, 0.d0/)
                call add_row(cel, 1_8, sa, a(1), a(1), q, scale)
            end do
        end do
    end subroutine element_loads
!
! Tendon at s (limit side) on the segment m of the path, tension pp and its
! derivative dp: axis point xa, local axes lam (columns) and local abscissa
! sl of the cell, eccentricity e, force f, df = d f / ds (global axes).
    subroutine tendon_at(m, s, side, pp, dp, xa, lam, sl, e, f, df)
        integer(kind=8), intent(in) :: m, side
        real(kind=8), intent(in) :: s, pp, dp
        real(kind=8), intent(out) :: xa(3), lam(3, 3), sl, e(3), f(3), df(3)
        real(kind=8) :: ey, ey1, ey2, ez, ez1, ez2, t(3), y(3), z(3), om(3), r1(3), r2(3)
        real(kind=8) :: e1(3), nr, tau(3), dtau(3), sg
        call trace_at(s, side, 1_8, ey, ey1, ey2)
        call trace_at(s, side, 2_8, ez, ez1, ez2)
        call bar_path_at(pg, m, s, xa, t, y, z, om, sl)
        sg = 1.d0
        if (prev(m)) sg = -1.d0
        lam(:, 1) = sg*t
        lam(:, 2) = sy(m)*y
        lam(:, 3) = sz(m)*z
        e = ey*y+ez*z
        e1 = ey1*y+ez1*z
        r1 = t+e1+cross3(om, e)
        r2 = cross3(om, t)+ey2*y+ez2*z+2.d0*cross3(om, e1)+cross3(om, cross3(om, e))
        nr = sqrt(sum(r1**2))
        tau = r1/nr
        dtau = (r2-tau*dot_product(tau, r2))/nr
        f = pp*tau
        df = dp*tau+pp*dtau
    end subroutine tendon_at
!
! loads of the curved segment m between the tendon abscissae i1..i2
    subroutine curved_loads(m, i1, i2)
        integer(kind=8), intent(in) :: m, i1, i2
        integer(kind=8), parameter :: ng = 16
        integer(kind=8) :: i, k, kk, ig, cel, info
        real(kind=8) :: sa, sb2, la, lb, pa, pb, dp, xa(3), xb(3), lam(3, 3), ea(3), eb(3)
        real(kind=8) :: fa(3), fb(3), dfa(3), dfb(3), qa(3), qb(3), ma(3), mb(3), sla, slb
        real(kind=8) :: mm(3, 3), m1(3, 3), m3(3, 3), rhs(3), q2(3), m2(3), s, w, xi, ph(3)
        real(kind=8) :: xg(ng), wg(ng), xs2(3), sl2, e2(3), f2(3), df2(3), fl(3), fr(3)
        real(kind=8) :: qi(3), mo(3), scale, lu(3, 3), qv(3)
        cel = pcel(m)
        scale = 1.d-14*p0*max(1.d0, ltot)
        call gauss_legendre(xg, wg)
        do i = i1, i2-1
            sa = xs(i)
            sb2 = xs(i+1)
            pa = psr(i)
            pb = psl(i+1)
            dp = (pb-pa)/(sb2-sa)
            call tendon_at(m, sa, 1_8, pa, dp, xa, lam, sla, ea, fa, dfa)
            qa = matmul(transpose(lam), dfa)
            ma = matmul(transpose(lam), cross3(ea, dfa))
            call tendon_at(m, sb2, -1_8, pb, dp, xb, lam, slb, eb, fb, dfb)
            qb = matmul(transpose(lam), dfb)
            mb = matmul(transpose(lam), cross3(eb, dfb))
! integrals of lam times the shape functions of the start, middle, end
            mm = 0.d0
            m1 = 0.d0
            m3 = 0.d0
            mo = 0.d0
            do ig = 1, ng
                xi = 0.5d0*(1.d0+xg(ig))
                s = sa+xi*(sb2-sa)
                w = 0.5d0*wg(ig)*(sb2-sa)
                ph = (/(1.d0-xi)*(1.d0-2.d0*xi), 4.d0*xi*(1.d0-xi), xi*(2.d0*xi-1.d0)/)
                call tendon_at(m, s, 1_8, pa+dp*(s-sa), dp, xs2, lu, sl2, e2, f2, df2)
                m1 = m1+w*ph(1)*lu
                mm = mm+w*ph(2)*lu
                m3 = m3+w*ph(3)*lu
            end do
! middle force: resultant F(b) - F(a)
            rhs = fb-fa-matmul(m1, qa)-matmul(m3, qb)
            call solve3(mm, rhs, q2, info)
            if (info .ne. 0) call utmess('F', 'PRECONT_13', sk=int_to_char8(cel))
! middle moment: moment about X(b), forces included
            do ig = 1, ng
                xi = 0.5d0*(1.d0+xg(ig))
                s = sa+xi*(sb2-sa)
                w = 0.5d0*wg(ig)*(sb2-sa)
                ph = (/(1.d0-xi)*(1.d0-2.d0*xi), 4.d0*xi*(1.d0-xi), xi*(2.d0*xi-1.d0)/)
                call tendon_at(m, s, 1_8, pa+dp*(s-sa), dp, xs2, lu, sl2, e2, f2, df2)
                qi = matmul(lu, ph(1)*qa+ph(2)*q2+ph(3)*qb)
                mo = mo+w*cross3(xs2-xb, qi)
            end do
            rhs = cross3(eb, fb)-cross3(xa+ea-xb, fa)-mo-matmul(m1, ma)-matmul(m3, mb)
            call solve3(mm, rhs, m2, info)
            if (info .ne. 0) call utmess('F', 'PRECONT_13', sk=int_to_char8(cel))
            la = min(sla, slb)
            lb = max(sla, slb)
            do k = 1, 6
                if (k .le. 3) then
                    qv = (/qa(k), q2(k), qb(k)/)
                else
                    kk = k-3
                    qv = (/ma(kk), m2(kk), mb(kk)/)
                end if
                if (sla .gt. slb) qv = qv(3:1:-1)
                call add_row(cel, 2_8, k, la, lb, qv, scale)
            end do
        end do
! concentrated: jump F(s+) - F(s-) of the force and its moment
        do i = i1, i2
            fl = 0.d0
            fr = 0.d0
            k = 1
            if (i .eq. i2) k = -1
            call tendon_at(m, xs(i), k, 0.d0, 0.d0, xa, lam, sla, ea, fa, dfa)
            if (i .gt. i1) call tendon_at(m, xs(i), -1_8, psl(i), 0.d0, xb, mm, slb, eb, fl, dfb)
            if (i .lt. i2) call tendon_at(m, xs(i), 1_8, psr(i), 0.d0, xb, mm, slb, eb, fr, dfb)
            qa = matmul(transpose(lam), fr-fl)
            ma = matmul(transpose(lam), cross3(ea, fr-fl))
            do k = 1, 6
                if (k .le. 3) then
                    qv = (/qa(k), 0.d0, 0.d0/)
                else
                    qv = (/ma(k-3), 0.d0, 0.d0/)
                end if
                call add_row(cel, 1_8, k, sla, sla, qv, scale)
            end do
        end do
    end subroutine curved_loads
!
! Solution x of a x = b (3 x 3, Cramer); info = 1 if a is singular
    subroutine solve3(a, b, x, info)
        real(kind=8), intent(in) :: a(3, 3), b(3)
        real(kind=8), intent(out) :: x(3)
        integer(kind=8), intent(out) :: info
        real(kind=8) :: d, c(3, 3)
        integer(kind=8) :: j
        d = det3(a)
        info = 0
        x = 0.d0
        if (abs(d) .le. 1.d-300 .or. abs(d) .le. 1.d-14*maxval(abs(a))**3) then
            info = 1
            return
        end if
        do j = 1, 3
            c = a
            c(:, j) = b
            x(j) = det3(c)/d
        end do
    end subroutine solve3
!
    function det3(a) result(d)
        real(kind=8), intent(in) :: a(3, 3)
        real(kind=8) :: d
        d = a(1, 1)*(a(2, 2)*a(3, 3)-a(2, 3)*a(3, 2))-a(1, 2)*(a(2, 1)*a(3, 3)-a(2, 3)*a(3, 1)) &
            +a(1, 3)*(a(2, 1)*a(3, 2)-a(2, 2)*a(3, 1))
    end function det3
!
    function cross3(a, b) result(c)
        real(kind=8), intent(in) :: a(3), b(3)
        real(kind=8) :: c(3)
        c(1) = a(2)*b(3)-a(3)*b(2)
        c(2) = a(3)*b(1)-a(1)*b(3)
        c(3) = a(1)*b(2)-a(2)*b(1)
    end function cross3
!
! Gauss-Legendre rule of 16 points on [-1, 1]
    subroutine gauss_legendre(x, w)
        real(kind=8), intent(out) :: x(16), w(16)
        integer(kind=8) :: i, j, it
        real(kind=8) :: z, p0l, p1l, p2l, dp
        do i = 1, 8
            z = cos(3.14159265358979323846d0*(dble(i)-0.25d0)/16.5d0)
            do it = 1, 100
                p0l = 1.d0
                p1l = z
                do j = 2, 16
                    p2l = ((2.d0*j-1.d0)*z*p1l-(j-1.d0)*p0l)/dble(j)
                    p0l = p1l
                    p1l = p2l
                end do
                dp = 16.d0*(z*p1l-p0l)/(z*z-1.d0)
                z = z-p1l/dp
                if (abs(p1l/dp) .lt. 1.d-16) exit
            end do
            x(i) = -z
            x(17-i) = z
            w(i) = 2.d0/((1.d0-z*z)*dp*dp)
            w(17-i) = w(i)
        end do
    end subroutine gauss_legendre
!
! force and moment of the tendon at the centroid: (H, H ey', H ez', T,
! ez H, -ey H)
    function force(st) result(f)
        real(kind=8), intent(in) :: st(8)
        real(kind=8) :: f(6)
        f(1) = st(2)
        f(2) = st(2)*st(5)
        f(3) = st(2)*st(6)
        f(4) = tor(st)
        f(5) = st(4)*st(2)
        f(6) = -st(3)*st(2)
    end function force
!
    function tor(st) result(r)
        real(kind=8), intent(in) :: st(8)
        real(kind=8) :: r
        r = st(2)*(st(3)*st(6)-st(4)*st(5))
    end function tor
!
    function dtor(st, hp) result(r)
        real(kind=8), intent(in) :: st(8), hp
        real(kind=8) :: r
        r = hp*(st(3)*st(6)-st(4)*st(5))+st(2)*(st(3)*st(8)-st(4)*st(7))
    end function dtor
!
! (H e')' = H' e' + H e''
    function dfy(st, hp, i1, i2) result(r)
        real(kind=8), intent(in) :: st(8), hp
        integer(kind=8), intent(in) :: i1, i2
        real(kind=8) :: r
        r = hp*st(i1)+st(2)*st(i2)
    end function dfy
!
    subroutine add_row(cel, kind, cmp, xa, xb, q, scale)
        integer(kind=8), intent(in) :: cel, kind, cmp
        real(kind=8), intent(in) :: xa, xb, q(3), scale
        integer(kind=8), allocatable :: ti(:)
        real(kind=8), allocatable :: tr(:), t2(:, :)
        integer(kind=8) :: mm
        if (maxval(abs(q)) .le. scale) return
        if (nr .eq. size(rcel)) then
            mm = 2*nr
            allocate (ti(mm))
            ti(1:nr) = rcel(1:nr)
            call move_alloc(ti, rcel)
            allocate (ti(mm))
            ti(1:nr) = rkind(1:nr)
            call move_alloc(ti, rkind)
            allocate (ti(mm))
            ti(1:nr) = rcmp(1:nr)
            call move_alloc(ti, rcmp)
            allocate (tr(mm))
            tr(1:nr) = rxa(1:nr)
            call move_alloc(tr, rxa)
            allocate (tr(mm))
            tr(1:nr) = rxb(1:nr)
            call move_alloc(tr, rxb)
            allocate (t2(3, mm))
            t2(:, 1:nr) = rq(:, 1:nr)
            call move_alloc(t2, rq)
        end if
        nr = nr+1
        rcel(nr) = cel
        rkind(nr) = kind
        rcmp(nr) = cmp
        rxa(nr) = xa
        rxb(nr) = xb
        rq(:, nr) = q
    end subroutine add_row
!
end subroutine op0083
