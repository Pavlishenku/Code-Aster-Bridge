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

subroutine op0008()
    use cable_module
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_FORME_CABLE
!
!     Form finding of a main suspension cable by the unstressed-length
!     method: the funicular of the hanger loads and of the cable's own
!     weight, each segment between two hanger points being an elastic
!     catenary (cable_module) in the vertical plane of its horizontal
!     tension. x is the axis of the bridge (cable abscissas increasing), z
!     is up; the cable is plane (points (x, z), y = 0) or spatial (points
!     (x, y, z)).
!
!     Segment i carries the tension vector T t = (Hx_i, Hy_i, V) (force of
!     the right part on the left part): its horizontal part is constant
!     along the segment, of magnitude H_i, and the catenary lies in the
!     vertical plane of (Hx_i, Hy_i). Its horizontal projection between the
!     imposed abscissas x_i, x_i+1 is (x_i+1 - x_i) H_i / Hx_i, from which
!     the unstrained length (cat_unstrained), then y and z of the next node.
!     A hanger carries the downward load P along its axis d (from the cable
!     point to its foot, d_z < 0): it applies F = P d / (-d_z) to the cable,
!     and the tension jumps by -F (V by +P, the horizontal part by -F_h).
!     A vertical hanger keeps the horizontal tension.
!     A hanger of weight wh per unit unstrained length (POIDS_LINEIQUE of
!     SUSPENTE) is a straight link: from its foot tension T_f = P l / (-d_z)
!     its tension grows by the axial part wa = wh (-d_z) / l of the weight,
!     its unstrained length follows from l = L0 + (T_f L0 + wa L0**2 / 2) / EA
!     (Hooke on the unstrained length, as the elastic catenary). Of its
!     weight W = wh L0, downwards, the axial part goes to the cable point
!     with the tension, the transverse part is shared equally between the
!     cable point and the foot (uniform load on the chord): the cable
!     carries the foot force, the axial part and half the transverse part
!     of W. The change of length by the own sag of an inclined hanger is
!     neglected.
!
!     The unknowns (Hx, Hy, V0) of the first segment are closed by
!       - y and z at the right anchorage = POINT_DROIT, and
!       - the sag below the chord at ABSC_FLECHE = FLECHE, or the
!         horizontal tension H of the first segment = TENSION_H,
!     a Newton iteration with a finite-difference Jacobian, damped so that
!     the residual decreases and Hx stays positive. The start is the
!     weightless plane funicular (simply supported moment / sag) in the
!     plane of the anchorage chord.
!
!     Back stays (RETENUE, frictionless saddles on the tower tops): a single
!     elastic catenary in the vertical plane from the saddle to its
!     anchorage, whose tension at the saddle equals the main cable's; its
!     (H, V) at the saddle are closed by the anchorage elevation and that
!     tension (Newton). The resultant of the two cable forces on each
!     saddle is the load the cable system brings to the tower.
!     A side span (RETENUE with ABSC, CHARGE, COTE_PIED: vertical hangers,
!     or SELLE = 'FIXE') is a polygon of elastic catenaries in that vertical
!     plane, its tension (H, V) at its left end closed by the elevation of
!     the other end and by the tension of the main cable at a frictionless
!     saddle (GLISSANTE), or by its own sag (FLECHE) or horizontal tension
!     (TENSION_H) at a fixed saddle (FIXE), whose tower then takes the
!     difference of the two tensions. All the spans are found in one call.
!     Tower flexibility (SOUPLESSE_PYLONE of RETENUE, diagonal flexibility
!     C of the tower top): POINT_GAUCHE / POINT_DROIT are the saddles under
!     no cable force, the saddle moves by d = C f, f the resultant of the
!     cable forces on it. The displacements d solve d - C f(d) = 0, a damped
!     Newton iteration with a finite-difference Jacobian, each evaluation
!     solving all the spans with the moved saddles.
!
!     Result: a table, one row per cable segment (ends, horizontal tension,
!     vertical components and tensions at both ends, chord, unstrained
!     length), per hanger with a foot (cable point, foot, axial force,
!     tensions at the cable point and at the foot, length, unstrained
!     length), per back stay
!     and per saddle.
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/infniv.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/utmess.h"
!
    integer(kind=8), parameter :: nbpara = 23
    character(len=16), parameter :: nompar(nbpara) = (/ &
                                    'ENTITE          ', 'NUMERO          ', &
                                    'X_DEBUT         ', 'Z_DEBUT         ', &
                                    'X_FIN           ', 'Z_FIN           ', &
                                    'H               ', 'V_DEBUT         ', &
                                    'V_FIN           ', 'T_DEBUT         ', &
                                    'T_FIN           ', 'LONG_CORDE      ', &
                                    'LONG_VIDE       ', 'FORCE_X         ', &
                                    'FORCE_Z         ', 'Y_DEBUT         ', &
                                    'Y_FIN           ', 'HX              ', &
                                    'HY              ', 'FORCE_Y         ', &
                                    'DX              ', 'DZ              ', &
                                    'DY              '/)
    character(len=3), parameter :: typpar(nbpara) = (/'K8 ', 'I  ', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'R  '/)
    integer(kind=8) :: ifm, niv, nbret, nsus, nh, np, nf, n, i, j, js, it, itmax, ier, k
    integer(kind=8) :: lh, nd, ifoot, jbad, nret, ir, npara
    real(kind=8) :: pa(3), pb(3), ea, w, f, xs, htar, prec, span, tol, ltot
    real(kind=8) :: u(3), un(3), du(3), r(3), rn(3), jac(3, 3), nrm, nrmn, lam, eps, hm, eah
    real(kind=8), allocatable :: xh(:), ph(:), ft(:, :), x(:), p(:), y(:), z(:), l0(:)
    real(kind=8), allocatable :: vl(:), vr(:), hxs(:), hys(:)
    integer(kind=8), allocatable :: ihg(:)
    real(kind=8) :: vreal(18), d(3), tax, lch, wh, l0h, ttop
    integer(kind=8) :: vint(1)
    complex(kind=8) :: vc(1)
    character(len=8) :: resu, vk(1), cote
    character(len=16) :: concep, k16bid, put(18)
    real(kind=8) :: panc(3), eab, wb, hb, vb0, vb1, tb0, tb1, sb, fs(3), es(2), dpl
    real(kind=8) :: bdx, bdz, bts, pl(3), pr(3), tsad, sfl, shtar, ssf
    real(kind=8), allocatable :: sxn(:), spn(:), szf(:), szn(:), sl0(:), svl(:), svr(:)
    real(kind=8), allocatable :: st0(:), st1(:)
    integer(kind=8), allocatable :: sih(:)
    integer(kind=8) :: nsh, nsn, sjs, smode, iside
    aster_logical :: sfoot, lright
    character(len=16) :: selle
    aster_logical :: bleft, lfleche, l3d
    real(kind=8) :: pa0(3), pb0(3), span0, csad(3, 2), dsad(3, 2), fsad(3, 2)
    aster_logical :: lflex, lrow
!
    call infmaj()
    call infniv(ifm, niv)
    call getres(resu, concep, k16bid)
!
! - points: (x, z) or (x, y, z), stored (x, y, z)
    call getvr8(' ', 'POINT_GAUCHE', nbval=0, nbret=nd)
    nd = -nd
    l3d = nd .eq. 3
    call read_point(' ', 0_8, 'POINT_GAUCHE', pa)
    call read_point(' ', 0_8, 'POINT_DROIT', pb)
    call getvr8(' ', 'RIGI_AXIALE', scal=ea, nbret=nbret)
    call getvr8(' ', 'POIDS_LINEIQUE', scal=w, nbret=nbret)
    call getvr8(' ', 'PRECISION', scal=prec, nbret=nbret)
    call getvis(' ', 'ITER_MAXI', scal=itmax, nbret=nbret)
    span = pb(1)-pa(1)
    if (span .le. 0.d0) call utmess('F', 'FORMECABLE_1')
    pa0 = pa
    pb0 = pb
    span0 = span
    call getvr8(' ', 'FLECHE', scal=f, nbret=nf)
    lfleche = nf .eq. 1
    if (lfleche) then
        call getvr8(' ', 'ABSC_FLECHE', scal=xs, nbret=nbret)
        if (xs .le. pa(1) .or. xs .ge. pb(1)) call utmess('F', 'FORMECABLE_2')
    else
        call getvr8(' ', 'TENSION_H', scal=htar, nbret=nbret)
    end if
!
! - hangers: ifoot = 0 without foot, 1 vertical with COTE_PIED, 2 POINT_PIED
    nh = 0
    np = 0
    nsus = 0
    ifoot = 0
    wh = 0.d0
    call getfac('SUSPENTE', nsus)
    if (nsus .eq. 1) then
        call getvr8('SUSPENTE', 'ABSC', iocc=1, nbval=0, nbret=nh)
        nh = -nh
        call getvr8('SUSPENTE', 'CHARGE', iocc=1, nbval=0, nbret=np)
        np = -np
        if (np .ne. 1 .and. np .ne. nh) call utmess('F', 'FORMECABLE_3')
        allocate (xh(nh), ph(nh), ft(3, nh))
        ft = 0.d0
        call getvr8('SUSPENTE', 'ABSC', iocc=1, nbval=nh, vect=xh, nbret=nbret)
        call getvr8('SUSPENTE', 'CHARGE', iocc=1, nbval=np, vect=ph, nbret=nbret)
        if (np .eq. 1) ph(2:nh) = ph(1)
        do i = 1, nh
            if (xh(i) .le. pa(1) .or. xh(i) .ge. pb(1)) call utmess('F', 'FORMECABLE_4')
            if (i .gt. 1) then
                if (xh(i) .le. xh(i-1)) call utmess('F', 'FORMECABLE_4')
            end if
        end do
        call getvr8('SUSPENTE', 'COTE_PIED', iocc=1, nbval=0, nbret=lh)
        lh = -lh
        if (lh .gt. 0) then
            if (lh .ne. nh) call utmess('F', 'FORMECABLE_5')
            call getvr8('SUSPENTE', 'COTE_PIED', iocc=1, nbval=nh, vect=ft(3, :), nbret=nbret)
            ifoot = 1
        end if
        call getvr8('SUSPENTE', 'POINT_PIED', iocc=1, nbval=0, nbret=lh)
        lh = -lh
        if (lh .gt. 0) then
            if (lh .ne. nd*nh) call utmess('F', 'FORMECABLE_11', si=nd)
            call read_feet()
            ifoot = 2
        end if
        if (ifoot .gt. 0) then
            call getvr8('SUSPENTE', 'RIGI_AXIALE', iocc=1, scal=eah, nbret=nbret)
            if (nbret .ne. 1) call utmess('F', 'FORMECABLE_5')
        end if
        call getvr8('SUSPENTE', 'POIDS_LINEIQUE', iocc=1, scal=wh, nbret=nbret)
        if (nbret .eq. 0) wh = 0.d0
        if (wh .gt. 0.d0 .and. ifoot .eq. 0) call utmess('F', 'FORMECABLE_13')
    else
        allocate (xh(0), ph(0), ft(3, 0))
    end if
!
! - nodes: anchorages, hangers, and the sag point (a node without load)
    tol = 1.d-9*span
    allocate (x(nh+3), p(nh+3), ihg(nh+3))
    n = 1
    x(1) = pa(1)
    p(1) = 0.d0
    ihg(1) = 0
    js = 0
    do i = 1, nh
        if (lfleche .and. js .eq. 0) then
            if (abs(xs-xh(i)) .le. tol) then
                js = n+1
            else if (xs .lt. xh(i)) then
                n = n+1
                x(n) = xs
                p(n) = 0.d0
                ihg(n) = 0
                js = n
            end if
        end if
        n = n+1
        x(n) = xh(i)
        p(n) = ph(i)
        ihg(n) = i
    end do
    if (lfleche .and. js .eq. 0) then
        n = n+1
        x(n) = xs
        p(n) = 0.d0
        ihg(n) = 0
        js = n
    end if
    n = n+1
    x(n) = pb(1)
    p(n) = 0.d0
    ihg(n) = 0
    allocate (y(n), z(n), l0(n-1), vl(n-1), vr(n-1), hxs(n-1), hys(n-1))
!
! - tower flexibilities at the saddles
    call read_flexibility()
!
! - table, filled by the last solution of the spans
    call tbcrsd(resu, 'G')
    npara = 15
    if (l3d) npara = 20
    call tbajpa(resu, npara, nompar(1:npara), typpar(1:npara))
    if (lflex) then
        npara = 2
        if (l3d) npara = 3
        call tbajpa(resu, npara, nompar(21:20+npara), typpar(21:20+npara))
    end if
    dsad = 0.d0
    fsad = 0.d0
    if (lflex) call tower_iteration()
    lrow = ASTER_TRUE
    call solve_spans()
    if (niv .ge. 1) write (ifm, '(A,3ES16.8,A,I4)') 'CALC_FORME_CABLE Hx, Hy, V0 =', u, &
        ' iterations', it-1
    deallocate (xh, ph, ft, x, p, ihg, y, z, l0, vl, vr, hxs, hys)
!
contains
!
    subroutine solve_spans()
! Main cable and back stays for the saddles moved by dsad; the rows of the
! table if lrow; the saddle forces in fsad.
        real(kind=8) :: psad(3)
        integer(kind=8) :: nn, nv
        pa = pa0+dsad(:, 1)
        pb = pb0+dsad(:, 2)
        span = pb(1)-pa(1)
        if (span .le. 0.d0) call utmess('F', 'FORMECABLE_1')
        if (nh .gt. 0) then
            if (xh(1) .le. pa(1) .or. xh(nh) .ge. pb(1)) call utmess('F', 'FORMECABLE_4')
        end if
        if (lfleche) then
            if (xs .le. pa(1) .or. xs .ge. pb(1)) call utmess('F', 'FORMECABLE_2')
        end if
        x(1) = pa(1)
        x(n) = pb(1)
!
! - start: weightless plane funicular in the plane of the anchorage chord
        ltot = norm2(pb-pa)
        call start_guess()
!
! - Newton on (Hx, Hy, V0)
        call residual(u, r, ier)
        if (ier .eq. 2) call utmess('F', 'FORMECABLE_8', si=jbad)
        if (ier .ne. 0) call utmess('F', 'FORMECABLE_6')
        nrm = maxval(abs(r))
        do it = 1, itmax
            if (nrm .le. prec*span) exit
            eps = 1.d-7
            do k = 1, 3
                un = u
                if (k .eq. 1) then
                    du(k) = eps*u(1)
                else
                    du(k) = eps*max(abs(u(k)), u(1))
                end if
                un(k) = u(k)+du(k)
                call residual(un, rn, ier)
                if (ier .ne. 0) call utmess('F', 'FORMECABLE_6')
                jac(:, k) = (rn-r)/du(k)
            end do
            du = -r
            call solve3(jac, du, ier)
            if (ier .ne. 0) call utmess('F', 'FORMECABLE_6')
            lam = 1.d0
            do k = 1, 60
                un = u+lam*du
                if (un(1) .gt. 0.d0) then
                    call residual(un, rn, ier)
                    if (ier .eq. 0) then
                        nrmn = maxval(abs(rn))
                        if (nrmn .lt. nrm .or. nrmn .le. prec*span) exit
                    end if
                end if
                lam = 0.5d0*lam
            end do
            if (k .gt. 60) call utmess('F', 'FORMECABLE_6')
            u = un
            r = rn
            nrm = nrmn
            if (niv .ge. 2) write (ifm, '(A,I4,4(1X,ES16.8))') 'CALC_FORME_CABLE iter', it, &
                u, nrm
        end do
        if (nrm .gt. prec*span) call utmess('F', 'FORMECABLE_7', si=itmax, sr=nrm)
        call march(u, ier)
!
! - rows of the main cable and of its hangers
        do i = 1, n-1
            hm = norm2((/hxs(i), hys(i)/))
            put(1:13) = nompar(1:13)
            vreal(1:11) = (/x(i), z(i), x(i+1), z(i+1), hm, vl(i), vr(i), &
                            sqrt(hm*hm+vl(i)**2), sqrt(hm*hm+vr(i)**2), &
                            norm2((/x(i+1)-x(i), y(i+1)-y(i), z(i+1)-z(i)/)), l0(i)/)
            put(14:17) = nompar(16:19)
            vreal(12:15) = (/y(i), y(i+1), hxs(i), hys(i)/)
            call add_row('CABLE', i, 13_8, 4_8)
        end do
        if (ifoot .gt. 0) then
            do i = 2, n-1
                j = ihg(i)
                if (j .eq. 0) cycle
                call hanger_axis(i, d)
                if (d(3) .ge. 0.d0) call utmess('F', 'FORMECABLE_8', si=j)
                lch = norm2(d)
                tax = ph(j)*lch/(-d(3))
                call hanger_length(lch, -d(3), tax, l0h, ttop)
                put(1:10) = (/nompar(1), nompar(2), nompar(3), nompar(4), nompar(5), nompar(6), &
                              nompar(10), nompar(11), nompar(12), nompar(13)/)
                vreal(1:8) = (/x(i), z(i), x(i)+d(1), z(i)+d(3), ttop, tax, lch, l0h/)
                put(11:12) = nompar(16:17)
                vreal(9:10) = (/y(i), y(i)+d(2)/)
                call add_row('SUSPENTE', j, 10_8, 2_8)
            end do
        end if
! - back stays and saddle forces
        call getfac('RETENUE', nret)
        do ir = 1, nret
            call getvtx('RETENUE', 'COTE', iocc=ir, scal=cote, nbret=nbret)
            call getvr8('RETENUE', 'POINT_ANCRAGE', iocc=ir, nbval=0, nbret=nbret)
            if (-nbret .ne. nd) call utmess('F', 'FORMECABLE_12')
            call read_point('RETENUE', ir, 'POINT_ANCRAGE', panc)
            call getvr8('RETENUE', 'RIGI_AXIALE', iocc=ir, scal=eab, nbret=nbret)
            if (nbret .eq. 0) eab = ea
            call getvr8('RETENUE', 'POIDS_LINEIQUE', iocc=ir, scal=wb, nbret=nbret)
            if (nbret .eq. 0) wb = w
            call getvtx('RETENUE', 'SELLE', iocc=ir, scal=selle, nbret=nbret)
            call getvr8('RETENUE', 'ABSC', iocc=ir, nbval=0, nbret=nsh)
            nsh = -nsh
            if (cote .eq. 'GAUCHE') then
                if (panc(1) .ge. pa(1)) call utmess('F', 'FORMECABLE_10')
                pl = panc
                pr = pa
                tsad = sqrt(hxs(1)**2+hys(1)**2+vl(1)**2)
                iside = 1
            else
                if (panc(1) .le. pb(1)) call utmess('F', 'FORMECABLE_10')
                pl = pb
                pr = panc
                tsad = sqrt(hxs(n-1)**2+hys(n-1)**2+vr(n-1)**2)
                iside = 2
            end if
            dpl = norm2(pr(1:2)-pl(1:2))
            es = (pr(1:2)-pl(1:2))/dpl
            if (nsh .eq. 0 .and. selle .eq. 'GLISSANTE') then
! --------- single catenary of the main cable's tension at the saddle
                call side_mode(ir)
                lright = ASTER_FALSE
                if (cote .eq. 'DROIT') lright = ASTER_TRUE
                call backstay(dpl, pr(3)-pl(3), tsad, lright)
                vreal(1:4) = (/pl(1), pl(3), pr(1), pr(3)/)
                vreal(12:13) = (/pl(2), pr(2)/)
                vreal(5:11) = (/hb, vb0, vb1, tb0, tb1, norm2(pr-pl), sb/)
                vreal(14:15) = hb*es
                put(1:13) = nompar(1:13)
                put(14:17) = nompar(16:19)
                call add_row('RETENUE', iside, 13_8, 4_8)
            else
                call side_span(ir, tsad)
            end if
            if (cote .eq. 'GAUCHE') then
                fs = (/hxs(1)-hb*es(1), hys(1)-hb*es(2), vl(1)-vb1/)
            else
                fs = (/hb*es(1)-hxs(n-1), hb*es(2)-hys(n-1), vb0-vr(n-1)/)
            end if
            fsad(:, iside) = fs
            if (.not. lrow) cycle
            psad = pa
            if (cote .eq. 'DROIT') psad = pb
            put(1:6) = (/nompar(1), nompar(2), nompar(3), nompar(4), nompar(14), nompar(15)/)
            vreal(1:4) = (/psad(1), psad(3), fs(1), fs(3)/)
            nn = 6
            nv = 4
            if (l3d) then
                put(7:8) = (/nompar(16), nompar(20)/)
                vreal(5:6) = (/psad(2), fs(2)/)
                nn = 8
                nv = 6
            end if
            if (lflex) then
                put(nn+1:nn+2) = nompar(21:22)
                vreal(nv+1:nv+2) = (/dsad(1, iside), dsad(3, iside)/)
                nn = nn+2
                nv = nv+2
                if (l3d) then
                    put(nn+1) = nompar(23)
                    vreal(nv+1) = dsad(2, iside)
                    nn = nn+1
                    nv = nv+1
                end if
            end if
            vk(1) = 'SELLE'
            vint(1) = iside
            call tbajli(resu, nn, put(1:nn), vint, vreal(1:nv), vc, vk, 0_8)
        end do
    end subroutine solve_spans
!
    subroutine read_flexibility()
! SOUPLESSE_PYLONE of each RETENUE: diagonal flexibility (x, z) or (x, y, z)
! of the tower top at its saddle, stored (x, y, z) in csad(:, side).
        integer(kind=8) :: io, nb, nr2, is
        real(kind=8) :: cv(3)
        character(len=8) :: cs
        csad = 0.d0
        call getfac('RETENUE', nr2)
        do io = 1, nr2
            call getvr8('RETENUE', 'SOUPLESSE_PYLONE', iocc=io, nbval=0, nbret=nb)
            if (nb .eq. 0) cycle
            if (-nb .ne. nd) call utmess('F', 'FORMECABLE_17', si=nd)
            call getvr8('RETENUE', 'SOUPLESSE_PYLONE', iocc=io, nbval=nd, vect=cv, nbret=nb)
            call getvtx('RETENUE', 'COTE', iocc=io, scal=cs, nbret=nb)
            is = 1
            if (cs .eq. 'DROIT') is = 2
            if (l3d) then
                csad(:, is) = cv
            else
                csad(:, is) = (/cv(1), 0.d0, cv(2)/)
            end if
        end do
        lflex = maxval(csad) .gt. 0.d0
    end subroutine read_flexibility
!
    subroutine tower_iteration()
! Saddle displacements d = C f(d): damped Newton iteration with a
! finite-difference Jacobian on the components of non-zero flexibility.
        integer(kind=8) :: m, ii, jj, kt, kl, ie, iu(6), ic(6)
        real(kind=8) :: g(6), gn(6), dg(6), aa(6, 6), sv(6), hst, nr, npp, ll
        m = 0
        do jj = 1, 2
            do ii = 1, 3
                if (csad(ii, jj) .gt. 0.d0) then
                    m = m+1
                    iu(m) = ii
                    ic(m) = jj
                end if
            end do
        end do
        call tower_res(m, iu, ic, g)
        nr = maxval(abs(g(1:m)))
        hst = 1.d-6*span0
        do kt = 1, itmax
            if (nr .le. prec*span0) exit
            do ii = 1, m
                sv(ii) = dsad(iu(ii), ic(ii))
            end do
            do jj = 1, m
                dsad(iu(jj), ic(jj)) = sv(jj)+hst
                call tower_res(m, iu, ic, gn)
                aa(1:m, jj) = (gn(1:m)-g(1:m))/hst
                dsad(iu(jj), ic(jj)) = sv(jj)
            end do
            dg(1:m) = -g(1:m)
            call gauss_solve(m, aa, dg, ie)
            if (ie .ne. 0) call utmess('F', 'FORMECABLE_6')
            ll = 1.d0
            do kl = 1, 30
                do ii = 1, m
                    dsad(iu(ii), ic(ii)) = sv(ii)+ll*dg(ii)
                end do
                call tower_res(m, iu, ic, gn)
                npp = maxval(abs(gn(1:m)))
                if (npp .lt. nr .or. npp .le. prec*span0) exit
                ll = 0.5d0*ll
            end do
            if (kl .gt. 30) call utmess('F', 'FORMECABLE_6')
            g = gn
            nr = npp
            if (niv .ge. 2) write (ifm, '(A,I4,1X,ES16.8)') 'CALC_FORME_CABLE pylones', kt, nr
        end do
        if (nr .gt. prec*span0) call utmess('F', 'FORMECABLE_7', si=itmax, sr=nr)
    end subroutine tower_iteration
!
    subroutine tower_res(m, iu, ic, g)
! Residuals d - C f(d) of the flexible components.
        integer(kind=8), intent(in) :: m, iu(6), ic(6)
        real(kind=8), intent(out) :: g(6)
        integer(kind=8) :: ii
        lrow = ASTER_FALSE
        call solve_spans()
        g = 0.d0
        do ii = 1, m
            g(ii) = dsad(iu(ii), ic(ii))-csad(iu(ii), ic(ii))*fsad(iu(ii), ic(ii))
        end do
    end subroutine tower_res
!
    subroutine gauss_solve(m, a, b, ierr)
! Solution of a (m x m) b = b by Gauss elimination with partial pivoting.
        integer(kind=8), intent(in) :: m
        real(kind=8), intent(inout) :: a(6, 6), b(6)
        integer(kind=8), intent(out) :: ierr
        integer(kind=8) :: ii, jj, kp
        real(kind=8) :: t(6), tb, fc
        ierr = 1
        do jj = 1, m
            kp = jj-1+maxloc(abs(a(jj:m, jj)), 1)
            if (a(kp, jj) .eq. 0.d0) return
            if (kp .ne. jj) then
                t(1:m) = a(jj, 1:m)
                a(jj, 1:m) = a(kp, 1:m)
                a(kp, 1:m) = t(1:m)
                tb = b(jj)
                b(jj) = b(kp)
                b(kp) = tb
            end if
            do ii = jj+1, m
                fc = a(ii, jj)/a(jj, jj)
                a(ii, jj:m) = a(ii, jj:m)-fc*a(jj, jj:m)
                b(ii) = b(ii)-fc*b(jj)
            end do
        end do
        do jj = m, 1, -1
            b(jj) = (b(jj)-dot_product(a(jj, jj+1:m), b(jj+1:m)))/a(jj, jj)
        end do
        ierr = 0
    end subroutine gauss_solve
!
    subroutine add_row(ent, num, n2, n3)
! Row of the table: put(1:n2-2) with vreal(1:n2-2), plus put(n2+1:n2+n3)
! with vreal(n2-1:n2+n3-2) for a spatial cable.
        character(len=*), intent(in) :: ent
        integer(kind=8), intent(in) :: num, n2, n3
        integer(kind=8) :: nn
        if (.not. lrow) return
        vk(1) = ent
        vint(1) = num
        nn = n2
        if (l3d) nn = n2+n3
        call tbajli(resu, nn, put(1:nn), vint, vreal(1:nn-2), vc, vk, 0_8)
    end subroutine add_row
!
    subroutine read_point(fact, iocc, kw, pt)
! (x, z) or (x, y, z) -> (x, y, z)
        character(len=*), intent(in) :: fact, kw
        integer(kind=8), intent(in) :: iocc
        real(kind=8), intent(out) :: pt(3)
        real(kind=8) :: v(3)
        integer(kind=8) :: nb
        if (fact .eq. ' ') then
            call getvr8(' ', kw, nbval=nd, vect=v, nbret=nb)
        else
            call getvr8(fact, kw, iocc=iocc, nbval=nd, vect=v, nbret=nb)
        end if
        if (nb .ne. nd) call utmess('F', 'FORMECABLE_12')
        if (l3d) then
            pt = v
        else
            pt = (/v(1), 0.d0, v(2)/)
        end if
    end subroutine read_point
!
    subroutine read_feet()
        real(kind=8), allocatable :: v(:)
        integer(kind=8) :: ii, nb
        allocate (v(nd*nh))
        call getvr8('SUSPENTE', 'POINT_PIED', iocc=1, nbval=nd*nh, vect=v, nbret=nb)
        do ii = 1, nh
            if (l3d) then
                ft(:, ii) = v(3*ii-2:3*ii)
            else
                ft(:, ii) = (/v(2*ii-1), 0.d0, v(2*ii)/)
            end if
        end do
        deallocate (v)
    end subroutine read_feet
!
    subroutine hanger_length(ll, drop, tf, l0, tt)
! Unstrained length l0 and tension tt at the cable point of a straight
! hanger of length ll, drop -d_z = drop and foot tension tf, whose weight wh
! per unit unstrained length adds wa = wh drop / ll per unit unstrained
! length to its tension upwards: ll = l0 + (tf l0 + wa l0**2 / 2) / EA.
        real(kind=8), intent(in) :: ll, drop, tf
        real(kind=8), intent(out) :: l0, tt
        real(kind=8) :: wa, aa
        wa = wh*drop/ll
        aa = 1.d0+tf/eah
        l0 = 2.d0*ll/(aa+sqrt(aa*aa+2.d0*wa*ll/eah))
        tt = tf+wa*l0
    end subroutine hanger_length
!
    subroutine hanger_axis(ii, dd)
! Axis of the hanger at node ii, from the cable point (to its foot).
        integer(kind=8), intent(in) :: ii
        real(kind=8), intent(out) :: dd(3)
        select case (ifoot)
        case (2)
            dd = ft(:, ihg(ii))-(/x(ii), y(ii), z(ii)/)
        case (1)
            dd = (/0.d0, 0.d0, ft(3, ihg(ii))-z(ii)/)
        case default
            dd = (/0.d0, 0.d0, -1.d0/)
        end select
    end subroutine hanger_axis
!
    subroutine march(uu, ierr)
! Funicular from the left anchorage for the tension (Hx, Hy, V0) = uu of
! the first segment: y, z, l0, vl, vr, hxs, hys. ierr = 1: a segment does
! not progress along x or its length is not found; 2: hanger jbad would
! be compressed (foot not below its cable point).
        real(kind=8), intent(in) :: uu(3)
        integer(kind=8), intent(out) :: ierr
        real(kind=8) :: hx, hy, v, hh, dsh, ddx, dz, v1, t0, t1, dd(3), ff(3), lh2, l0h2, th2
        real(kind=8) :: wv(3), wp(3)
        integer(kind=8) :: ii
        ierr = 0
        y(1) = pa(2)
        z(1) = pa(3)
        hx = uu(1)
        hy = uu(2)
        v = uu(3)
        do ii = 1, n-1
            if (hx .le. 0.d0) then
                ierr = 1
                return
            end if
            hh = sqrt(hx*hx+hy*hy)
            hxs(ii) = hx
            hys(ii) = hy
            vl(ii) = v
            dsh = (x(ii+1)-x(ii))*hh/hx
            call cat_unstrained(dsh, hh, v, w, ea, l0(ii), ierr)
            if (ierr .ne. 0) return
            call cat_segment(l0(ii), hh, v, w, ea, ddx, dz, v1, t0, t1)
            y(ii+1) = y(ii)+dsh*hy/hh
            z(ii+1) = z(ii)+dz
            vr(ii) = v1
            v = v1
            if (ii .eq. n-1) exit
            if (ihg(ii+1) .eq. 0) cycle
            call hanger_axis(ii+1, dd)
            if (ifoot .eq. 2 .and. dd(3) .ge. 0.d0) then
                jbad = ihg(ii+1)
                ierr = 2
                return
            end if
            ff = (/0.d0, 0.d0, -p(ii+1)/)
            if (ifoot .eq. 2) ff = p(ii+1)*dd/(-dd(3))
            if (wh .gt. 0.d0) then
                if (dd(3) .ge. 0.d0) then
                    jbad = ihg(ii+1)
                    ierr = 2
                    return
                end if
                lh2 = norm2(dd)
                call hanger_length(lh2, -dd(3), p(ii+1)*lh2/(-dd(3)), l0h2, th2)
! -------------- weight W: axial part to the cable point, transverse part
!                shared equally between the cable point and the foot
                wv = (/0.d0, 0.d0, -wh*l0h2/)
                wp = dot_product(wv, dd)/(lh2*lh2)*dd
                ff = ff+wp+0.5d0*(wv-wp)
            end if
            hx = hx-ff(1)
            hy = hy-ff(2)
            v = v1-ff(3)
        end do
    end subroutine march
!
    subroutine residual(uu, rr, ierr)
        real(kind=8), intent(in) :: uu(3)
        real(kind=8), intent(out) :: rr(3)
        integer(kind=8), intent(out) :: ierr
        call march(uu, ierr)
        rr = 0.d0
        if (ierr .ne. 0) return
        rr(1) = y(n)-pb(2)
        rr(2) = z(n)-pb(3)
        if (lfleche) then
            rr(3) = pa(3)+(pb(3)-pa(3))*(x(js)-pa(1))/span-z(js)-f
        else
            rr(3) = (sqrt(uu(1)**2+uu(2)**2)-htar)/htar*span
        end if
    end subroutine residual
!
    subroutine solve3(a, b, ierr)
! Gaussian elimination with partial pivoting: a x = b, x in b.
        real(kind=8), intent(inout) :: a(3, 3), b(3)
        integer(kind=8), intent(out) :: ierr
        integer(kind=8) :: c, rr, piv
        real(kind=8) :: row(3), tmp, fac
        ierr = 0
        do c = 1, 3
            piv = c-1+maxloc(abs(a(c:3, c)), 1)
            if (a(piv, c) .eq. 0.d0) then
                ierr = 1
                return
            end if
            if (piv .ne. c) then
                row = a(c, :)
                a(c, :) = a(piv, :)
                a(piv, :) = row
                tmp = b(c)
                b(c) = b(piv)
                b(piv) = tmp
            end if
            do rr = c+1, 3
                fac = a(rr, c)/a(c, c)
                a(rr, :) = a(rr, :)-fac*a(c, :)
                b(rr) = b(rr)-fac*b(c)
            end do
        end do
        do c = 3, 1, -1
            b(c) = (b(c)-dot_product(a(c, c+1:3), b(c+1:3)))/a(c, c)
        end do
    end subroutine solve3
!
    subroutine backstay(dx, dzz, ts, left_end)
! Elastic catenary in its vertical plane, of horizontal projection dx and
! rise dzz from its left end to its right end, whose tension at the saddle
! end (left if left_end, else right) is ts: sets hb, vb0, vb1, tb0, tb1, sb.
        real(kind=8), intent(in) :: dx, dzz, ts
        aster_logical, intent(in) :: left_end
        real(kind=8) :: ch, rr(2), rp(2), jj(2, 2), dd(2), dt, nr, npp, hh, vv, ll, ee
        integer(kind=8) :: itb, kk, ie
        bdx = dx
        bdz = dzz
        bts = ts
        bleft = left_end
        ch = sqrt(dx*dx+bdz*bdz)
        hb = ts*dx/ch
        vb0 = hb*bdz/dx-0.5d0*wb*ch
        call bs_res(hb, vb0, rr, ie)
        if (ie .ne. 0) call utmess('F', 'FORMECABLE_6')
        nr = max(abs(rr(1))/dx, abs(rr(2))/ts)
        do itb = 1, itmax
            if (nr .le. prec) exit
            ee = 1.d-7
            call bs_res(hb*(1.d0+ee), vb0, rp, ie)
            jj(:, 1) = (rp-rr)/(ee*hb)
            call bs_res(hb, vb0+ee*max(abs(vb0), hb), rp, ie)
            jj(:, 2) = (rp-rr)/(ee*max(abs(vb0), hb))
            dt = jj(1, 1)*jj(2, 2)-jj(1, 2)*jj(2, 1)
            if (dt .eq. 0.d0) call utmess('F', 'FORMECABLE_6')
            dd(1) = -(jj(2, 2)*rr(1)-jj(1, 2)*rr(2))/dt
            dd(2) = -(-jj(2, 1)*rr(1)+jj(1, 1)*rr(2))/dt
            ll = 1.d0
            do kk = 1, 60
                hh = hb+ll*dd(1)
                vv = vb0+ll*dd(2)
                if (hh .gt. 0.d0) then
                    call bs_res(hh, vv, rp, ie)
                    if (ie .eq. 0) then
                        npp = max(abs(rp(1))/dx, abs(rp(2))/ts)
                        if (npp .lt. nr .or. npp .le. prec) exit
                    end if
                end if
                ll = 0.5d0*ll
            end do
            if (kk .gt. 60) call utmess('F', 'FORMECABLE_6')
            hb = hh
            vb0 = vv
            rr = rp
            nr = npp
        end do
        if (nr .gt. prec) call utmess('F', 'FORMECABLE_7', si=itmax, sr=nr)
        call bs_res(hb, vb0, rr, ie)
    end subroutine backstay
!
    subroutine bs_res(hq, vq, res, ierr)
! Back stay residuals: anchorage elevation, tension at the saddle end.
        real(kind=8), intent(in) :: hq, vq
        real(kind=8), intent(out) :: res(2)
        integer(kind=8), intent(out) :: ierr
        real(kind=8) :: ddx, ddz
        call cat_unstrained(bdx, hq, vq, wb, eab, sb, ierr)
        if (ierr .ne. 0) return
        call cat_segment(sb, hq, vq, wb, eab, ddx, ddz, vb1, tb0, tb1)
        res(1) = ddz-bdz
        if (bleft) then
            res(2) = tb0-bts
        else
            res(2) = tb1-bts
        end if
    end subroutine bs_res
!
    subroutine side_mode(iocc)
! Closing condition of a side span: 1 GLISSANTE (tension of the main cable
! at the saddle), 2 FIXE with FLECHE at ABSC_FLECHE, 3 FIXE with TENSION_H.
        integer(kind=8), intent(in) :: iocc
        integer(kind=8) :: nf2, nt2, nb2
        call getvr8('RETENUE', 'FLECHE', iocc=iocc, scal=sfl, nbret=nf2)
        call getvr8('RETENUE', 'TENSION_H', iocc=iocc, scal=shtar, nbret=nt2)
        if (selle .eq. 'GLISSANTE') then
            if (nf2+nt2 .ne. 0) call utmess('F', 'FORMECABLE_14')
            smode = 1
        else if (nf2 .eq. 1) then
            call getvr8('RETENUE', 'ABSC_FLECHE', iocc=iocc, scal=ssf, nbret=nb2)
            if (ssf .le. pl(1) .or. ssf .ge. pr(1)) call utmess('F', 'FORMECABLE_15')
            if (sfl .le. 0.d0) call utmess('F', 'FORMECABLE_9')
            smode = 2
        else if (nt2 .eq. 1) then
            if (shtar .le. 0.d0) call utmess('F', 'FORMECABLE_9')
            smode = 3
        else
            call utmess('F', 'FORMECABLE_14')
        end if
    end subroutine side_mode
!
    subroutine side_span(iocc, tsd)
! Side span with hangers or a fixed saddle: polygon of elastic catenaries
! in the vertical plane from pl to pr, nodes at the horizontal distances sxn
! from pl. The tension (hb, vb0) at pl is closed by the elevation of pr and
! by the condition of side_mode; the hangers are vertical (loads CHARGE,
! feet COTE_PIED with the rigidity and weight of SUSPENTE). Writes the
! rows RIVE_G / RIVE_D (segments) and SUSP_G / SUSP_D (hangers with a
! foot); sets hb, vb0, vb1 for the saddle force.
        integer(kind=8), intent(in) :: iocc
        real(kind=8), intent(in) :: tsd
        real(kind=8), allocatable :: xr(:), pq(:), zq(:)
        real(kind=8) :: rr(2), rp(2), jj(2, 2), dd(2), dt, nr, npp, hh, vv, ll, ee, ra, qq
        real(kind=8) :: mm, ch, sc, xa, xb, lq, l0q, tq
        integer(kind=8) :: nb2, nq, nz, itb, kk, ie, ii, jh
        character(len=8) :: ent
        call side_mode(iocc)
        allocate (xr(nsh), pq(nsh), zq(nsh))
        if (nsh .gt. 0) then
            call getvr8('RETENUE', 'ABSC', iocc=iocc, nbval=nsh, vect=xr, nbret=nb2)
            call getvr8('RETENUE', 'CHARGE', iocc=iocc, nbval=0, nbret=nq)
            nq = -nq
            if (nq .ne. 1 .and. nq .ne. nsh) call utmess('F', 'FORMECABLE_3')
            call getvr8('RETENUE', 'CHARGE', iocc=iocc, nbval=nq, vect=pq, nbret=nb2)
            if (nq .eq. 1) pq(2:nsh) = pq(1)
            call getvr8('RETENUE', 'COTE_PIED', iocc=iocc, nbval=0, nbret=nz)
            nz = -nz
            sfoot = nz .gt. 0
            if (sfoot) then
                if (nz .ne. nsh) call utmess('F', 'FORMECABLE_5')
                if (ifoot .eq. 0) call utmess('F', 'FORMECABLE_16')
                call getvr8('RETENUE', 'COTE_PIED', iocc=iocc, nbval=nsh, vect=zq, nbret=nb2)
            end if
            do ii = 1, nsh
                if (xr(ii) .le. pl(1) .or. xr(ii) .ge. pr(1)) call utmess('F', 'FORMECABLE_15')
                if (ii .gt. 1) then
                    if (xr(ii) .le. xr(ii-1)) call utmess('F', 'FORMECABLE_15')
                end if
            end do
        else
            sfoot = ASTER_FALSE
        end if
! - nodes: pl, hangers and the sag point, pr (distances along the plane)
        allocate (sxn(nsh+3), spn(nsh+3), szf(nsh+3), sih(nsh+3), szn(nsh+3))
        allocate (sl0(nsh+2), svl(nsh+2), svr(nsh+2), st0(nsh+2), st1(nsh+2))
        sc = 1.d0/es(1)
        nsn = 1
        sxn(1) = 0.d0
        spn(1) = 0.d0
        sih(1) = 0
        sjs = 0
        do ii = 1, nsh
            if (smode .eq. 2 .and. sjs .eq. 0) then
                if (abs(ssf-xr(ii)) .le. 1.d-9*dpl) then
                    sjs = nsn+1
                else if (ssf .lt. xr(ii)) then
                    nsn = nsn+1
                    sxn(nsn) = (ssf-pl(1))*sc
                    spn(nsn) = 0.d0
                    sih(nsn) = 0
                    sjs = nsn
                end if
            end if
            nsn = nsn+1
            sxn(nsn) = (xr(ii)-pl(1))*sc
            spn(nsn) = pq(ii)
            szf(nsn) = zq(ii)
            sih(nsn) = ii
        end do
        if (smode .eq. 2 .and. sjs .eq. 0) then
            nsn = nsn+1
            sxn(nsn) = (ssf-pl(1))*sc
            spn(nsn) = 0.d0
            sih(nsn) = 0
            sjs = nsn
        end if
        nsn = nsn+1
        sxn(nsn) = dpl
        spn(nsn) = 0.d0
        sih(nsn) = 0
! - start: weightless funicular on the chord (simply supported moments)
        ch = norm2(pr-pl)
        qq = wb*ch/dpl
        ra = 0.5d0*qq*dpl
        do ii = 2, nsn-1
            ra = ra+spn(ii)*(dpl-sxn(ii))/dpl
        end do
        select case (smode)
        case (1)
            hh = tsd*dpl/ch
        case (2)
            mm = ra*sxn(sjs)-0.5d0*qq*sxn(sjs)**2
            do ii = 2, sjs-1
                mm = mm-spn(ii)*(sxn(sjs)-sxn(ii))
            end do
            if (mm .le. 0.d0) call utmess('F', 'FORMECABLE_9')
            hh = mm/sfl
        case default
            hh = shtar
        end select
        hb = hh
        vb0 = hh*(pr(3)-pl(3))/dpl-ra
! - damped Newton on (hb, vb0), finite-difference Jacobian
        call side_res(hb, vb0, tsd, rr, ie)
        if (ie .ne. 0) call utmess('F', 'FORMECABLE_6')
        nr = maxval(abs(rr))
        do itb = 1, itmax
            if (nr .le. prec) exit
            ee = 1.d-7
            call side_res(hb*(1.d0+ee), vb0, tsd, rp, ie)
            jj(:, 1) = (rp-rr)/(ee*hb)
            call side_res(hb, vb0+ee*max(abs(vb0), hb), tsd, rp, ie)
            jj(:, 2) = (rp-rr)/(ee*max(abs(vb0), hb))
            dt = jj(1, 1)*jj(2, 2)-jj(1, 2)*jj(2, 1)
            if (dt .eq. 0.d0) call utmess('F', 'FORMECABLE_6')
            dd(1) = -(jj(2, 2)*rr(1)-jj(1, 2)*rr(2))/dt
            dd(2) = -(-jj(2, 1)*rr(1)+jj(1, 1)*rr(2))/dt
            ll = 1.d0
            do kk = 1, 60
                hh = hb+ll*dd(1)
                vv = vb0+ll*dd(2)
                if (hh .gt. 0.d0) then
                    call side_res(hh, vv, tsd, rp, ie)
                    if (ie .eq. 0) then
                        npp = maxval(abs(rp))
                        if (npp .lt. nr .or. npp .le. prec) exit
                    end if
                end if
                ll = 0.5d0*ll
            end do
            if (kk .gt. 60) call utmess('F', 'FORMECABLE_6')
            hb = hh
            vb0 = vv
            rr = rp
            nr = npp
        end do
        if (nr .gt. prec) call utmess('F', 'FORMECABLE_7', si=itmax, sr=nr)
        call side_res(hb, vb0, tsd, rr, ie)
        vb1 = svr(nsn-1)
! - rows: segments, then hangers with a foot
        ent = 'RIVE_G'
        if (pl(1) .ge. pb(1)) ent = 'RIVE_D'
        put(1:13) = nompar(1:13)
        put(14:17) = nompar(16:19)
        do ii = 1, nsn-1
            xa = pl(1)+sxn(ii)*es(1)
            xb = pl(1)+sxn(ii+1)*es(1)
            vreal(1:11) = (/xa, szn(ii), xb, szn(ii+1), hb, svl(ii), svr(ii), st0(ii), &
                            st1(ii), norm2((/sxn(ii+1)-sxn(ii), szn(ii+1)-szn(ii)/)), sl0(ii)/)
            vreal(12:15) = (/pl(2)+sxn(ii)*es(2), pl(2)+sxn(ii+1)*es(2), hb*es(1), hb*es(2)/)
            call add_row(ent, ii, 13_8, 4_8)
        end do
        if (sfoot) then
            ent = 'SUSP_G'
            if (pl(1) .ge. pb(1)) ent = 'SUSP_D'
            put(1:10) = (/nompar(1), nompar(2), nompar(3), nompar(4), nompar(5), nompar(6), &
                          nompar(10), nompar(11), nompar(12), nompar(13)/)
            put(11:12) = nompar(16:17)
            do ii = 2, nsn-1
                jh = sih(ii)
                if (jh .eq. 0) cycle
                xa = pl(1)+sxn(ii)*es(1)
                lq = szn(ii)-szf(ii)
                call hanger_length(lq, lq, spn(ii), l0q, tq)
                vreal(1:8) = (/xa, szn(ii), xa, szf(ii), tq, spn(ii), lq, l0q/)
                vreal(9:10) = pl(2)+sxn(ii)*es(2)
                call add_row(ent, jh, 10_8, 2_8)
            end do
        end if
        deallocate (xr, pq, zq, sxn, spn, szf, sih, szn, sl0, svl, svr, st0, st1)
    end subroutine side_span
!
    subroutine side_res(hq, vq, tsd, res, ierr)
! March of the side span from pl for the tension (hq, vq): residuals of
! the elevation of pr (/ dpl) and of the closing condition.
        real(kind=8), intent(in) :: hq, vq, tsd
        real(kind=8), intent(out) :: res(2)
        integer(kind=8), intent(out) :: ierr
        real(kind=8) :: v, ddx, dz, v1, lq, l0q, tq
        integer(kind=8) :: ii
        ierr = 0
        res = 0.d0
        szn(1) = pl(3)
        v = vq
        do ii = 1, nsn-1
            call cat_unstrained(sxn(ii+1)-sxn(ii), hq, v, wb, eab, sl0(ii), ierr)
            if (ierr .ne. 0) return
            call cat_segment(sl0(ii), hq, v, wb, eab, ddx, dz, v1, st0(ii), st1(ii))
            svl(ii) = v
            svr(ii) = v1
            szn(ii+1) = szn(ii)+dz
            v = v1
            if (ii .eq. nsn-1) exit
            if (sih(ii+1) .eq. 0) cycle
            v = v1+spn(ii+1)
            if (sfoot .and. wh .gt. 0.d0) then
                lq = szn(ii+1)-szf(ii+1)
                if (lq .le. 0.d0) then
                    ierr = 2
                    return
                end if
                call hanger_length(lq, lq, spn(ii+1), l0q, tq)
                v = v+wh*l0q
            end if
        end do
        res(1) = (szn(nsn)-pr(3))/dpl
        select case (smode)
        case (1)
            if (pl(1) .ge. pb(1)) then
                res(2) = (st0(1)-tsd)/tsd
            else
                res(2) = (st1(nsn-1)-tsd)/tsd
            end if
        case (2)
            res(2) = (pl(3)+(pr(3)-pl(3))*sxn(sjs)/dpl-szn(sjs)-sfl)/dpl
        case default
            res(2) = (hq-shtar)/shtar
        end select
    end subroutine side_res
!
    subroutine start_guess()
! Weightless plane funicular in the vertical plane of the anchorage chord:
! Hx = M / f with the moments of the simply supported span along x.
        real(kind=8) :: ra, m, q, xx
        integer(kind=8) :: ii
        q = w*ltot/span
        ra = 0.5d0*q*span
        do ii = 2, n-1
            ra = ra+p(ii)*(pb(1)-x(ii))/span
        end do
        if (lfleche) then
            xx = x(js)-pa(1)
            m = ra*xx-0.5d0*q*xx*xx
            do ii = 2, js-1
                m = m-p(ii)*(x(js)-x(ii))
            end do
            if (m .le. 0.d0 .or. f .le. 0.d0) call utmess('F', 'FORMECABLE_9')
            u(1) = m/f
        else
            if (htar .le. 0.d0) call utmess('F', 'FORMECABLE_9')
            u(1) = htar*span/norm2(pb(1:2)-pa(1:2))
        end if
        u(2) = u(1)*(pb(2)-pa(2))/span
        u(3) = u(1)*(pb(3)-pa(3))/span-ra
    end subroutine start_guess
!
end subroutine op0008
