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

subroutine op0182()
    use trafic_module
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_TRAFIC
!
!     Extreme effects of traffic loads on influence lines (functions of
!     the curvilinear abscissa, linear interpolation, zero outside their
!     definition interval: the deck).
!
!     For each influence line and each load (CHARGE occurrence):
!       - convoy of axles (ABSC_ESSIEU, CHARGE_ESSIEU) and of uniform
!         segments (ABSC_SEGMENT, LONG_SEGMENT, INTENSITE_SEGMENT, a finite
!         length of load such as a track); see convoy_extremes for the
!         exact search with segments. Without segments: the convoy slides along the
!         line, in one or both directions. The effect sum_k P_k eta(r+d_k)
!         is piecewise linear in the reference position r, with breakpoints
!         where an axle meets a vertex of the line (or a deck end, where an
!         axle enters and is counted on the end); its extremes are therefore
!         reached on the finite set r = x_j - d_k, all of which are visited.
!         The empty deck (effect 0) is a valid traffic state.
!       - uniform load REPARTIE q, free to load any part of the deck:
!         max = q * (area of eta > 0), min = q * (area of eta < 0), the areas
!         being exact for the piecewise linear line (zero crossings split).
!       - both are added (independent placements) and multiplied by COEF.
!       - MODELE='LM1' / 'LM2' fill the axles and the uniform load from the
!         characteristic values of EN 1991-2 (table 4.2, 4.3.3) and the
!         user's adjustment factors.
!       - vehicles (VEHICULE, or MODELE='BC' / 'BT' / 'MC120' of the
!         Fascicule 61 titre II, t = 9806.65 N): axles with wheels, footprints,
!         up to NB_PAR_FILE vehicles per file at least LONGUEUR apart
!         (trafic_module, veh_file_extremes), times the coefficient of the
!         number of loaded files.
!       - MODELE='A_L': Fascicule 61 A(l), density depending on the loaded
!         length, on the most unfavourable set of sign zones (al_extreme).
!       - MODELE='LM71', 'SW0', 'SW2': EN 1991-2 railway models (rail_line).
!
!     Influence surfaces (SURFACE_INFL, from CALC_SURF_INFL on a node grid, or
!     LIGNE_INFL times a transverse coefficient K(y): table or Courbon) are
!     bilinear on the grid. On a surface, the vehicles run in files of width
!     LARGEUR across the carriageway (CHAUSSEE): for each transverse position
!     of a file the longitudinal search above, then the best set of files
!     (file_set_extremes); REPARTIE (N/m2) loads the favourable parts of the
!     carriageway (surf_sign_integral).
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
#include "asterfort/infniv.h"
#include "asterfort/jeexin.h"
#include "asterfort/jexnom.h"
#include "asterfort/jedema.h"
#include "asterfort/jelira.h"
#include "asterfort/jemarq.h"
#include "asterfort/jeveuo.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/tbexve.h"
#include "asterfort/utmess.h"
!
    integer(kind=8), parameter :: nbpara = 16
    character(len=16), parameter :: nompar(nbpara) = (/ &
                                    'LIGNE           ', 'CHARGE          ', &
                                    'MAX             ', 'ABSC_MAX        ', &
                                    'SENS_MAX        ', 'MIN             ', &
                                    'ABSC_MIN        ', 'SENS_MIN        ', &
                                    'ABSC2_MAX       ', 'ABSC2_MIN       ', &
                                    'LONG_MAX        ', 'LONG_MIN        ', &
                                    'ORDO_MAX        ', 'ORDO_MIN        ', &
                                    'NB_FILE_MAX     ', 'NB_FILE_MIN     '/)
    character(len=3), parameter :: typpar(nbpara) = (/'K24', 'K24', 'R  ', 'R  ', &
                                                      'K8 ', 'R  ', 'R  ', 'K8 ', &
                                                      'R  ', 'R  ', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'I  ', 'I  '/)
    integer(kind=8) :: ifm, niv, nbret, nbligne, nbcharge, il, ic, n, nval, nax, i
    integer(kind=8) :: idir, ipar, nbput
    real(kind=8) :: q, coef, apos, aneg, emax, emin, rmax, rmin
    real(kind=8) :: vr(10)
    integer(kind=8) :: vi(2)
    complex(kind=8) :: vc(1)
    character(len=8) :: resu, smax, smin, sensk(2)
    character(len=16) :: concep, k16bid, sens
    character(len=19) :: fonc
    character(len=8) :: tabinf, typx, typy
    character(len=16) :: npinf
    real(kind=8), pointer :: tvx(:) => null(), tvy(:) => null()
    integer(kind=8) :: nty
    character(len=24) :: nomlig, nomcha, kval(2), vk(4)
    character(len=16) :: putpar(nbpara)
    character(len=24), pointer :: prol(:) => null()
    real(kind=8), pointer :: vale(:) => null()
    real(kind=8), allocatable :: xil(:), yil(:), dax(:), pax(:), cum(:)
    real(kind=8), allocatable :: sseg(:), lseg(:), wseg(:)
    integer(kind=8) :: nseg, nb1, nb2
    aster_logical :: lmax, lmin
! - EN 1991-2 table 4.2: tandem axle loads Q_ik (lanes 1 to 3), UDL q_1k and
!   q_ik (i >= 2) ; LM2 axle load (4.3.3)
    real(kind=8), parameter :: qtsk(3) = (/300.d3, 200.d3, 100.d3/)
    real(kind=8), parameter :: q1k = 9.d3, qik = 2.5d3, qak = 400.d3
    character(len=8) :: modele
! - French national annex NF EN 1991-2/NA 4.3.2(3), traffic classes 1 and 2
!   (Setra guide "Eurocodes 0 et 1 - ponts routes", 2010, table 2-5):
!   tandem alpha_Q1, alpha_Q2 = alpha_Q3 ; UDL alpha_q1, alpha_qi (i >= 2) = alpha_qr
    real(kind=8), parameter :: alphats(3, 2) = reshape((/1.d0, 1.d0, 1.d0, &
                                                         0.9d0, 0.8d0, 0.8d0/), (/3, 2/))
    real(kind=8), parameter :: alphaudl(2, 2) = reshape((/1.d0, 1.2d0, &
                                                          0.7d0, 1.d0/), (/2, 2/))
    integer(kind=8) :: classe
    integer(kind=8) :: rang
! - Fascicule 61 titre II: tonne-force, a1 (art. 4.2.2, by bridge class and
!   number of loaded lanes), v0 (a2 = v0 / v), bc (art. 5.2.2) and bt
!   (art. 5.4.2) by class and number of files
    real(kind=8), parameter :: tf = 9806.65d0
    real(kind=8), parameter :: fa1(5, 3) = reshape((/1.d0, 1.d0, 0.9d0, 0.75d0, 0.7d0, &
                                                     1.d0, 0.9d0, 0.d0, 0.d0, 0.d0, &
                                                     0.9d0, 0.8d0, 0.d0, 0.d0, 0.d0/), &
                                                   (/5, 3/))
    real(kind=8), parameter :: fv0(3) = (/3.5d0, 3.d0, 2.75d0/)
    real(kind=8), parameter :: fbc(5, 3) = reshape((/1.2d0, 1.1d0, 0.95d0, 0.8d0, 0.7d0, &
                                                     1.d0, 1.d0, 0.d0, 0.d0, 0.d0, &
                                                     1.d0, 0.8d0, 0.d0, 0.d0, 0.d0/), &
                                                   (/5, 3/))
    real(kind=8), parameter :: fbt(2) = (/1.d0, 0.9d0/)
    integer(kind=8) :: clpont, nfile
    real(kind=8) :: period, r2max, r2min, lchmax, lchmin, emaxl, eminl
    aster_logical :: l2max, l2min, lal, lrail
! - influence surfaces and vehicles
    integer(kind=8) :: nbsurf, nbveh, iinf, nx, ny, nk, npou, ipou, nchau, j, a, kmax, kmx, kmn
    integer(kind=8) :: vnax, mfile, ncoef, nfgiven, nc, nb, idx, nmx, nmn, iw, nw, jgrp, nbno, iret
    real(kind=8) :: chaus(2), cy0, cy1, ylo, yhi, wfile, pitch, wveh, sw, yy, ext, tol, cveh
    real(kind=8) :: e1, e2, wsum, ycen, sumk, ordmax, ordmin
    aster_logical :: l2d, lveh, lfoot, lordmx, lordmn, lfront
    character(len=8) :: mailla, empr
    character(len=16) :: nomveh
    character(len=24) :: grno
    real(kind=8), allocatable :: gx(:), gy(:), eta(:, :), kt(:), ypou(:), wpou(:)
    real(kind=8), allocatable :: vd(:), vp(:), vg(:), vil(:), vit(:), coefs(:), ile(:), ite(:)
    real(kind=8), allocatable :: dd(:), h(:, :), col(:), pmx(:), pmn(:), cand(:)
    real(kind=8), allocatable :: pamx(:, :), pamn(:, :)
    real(kind=8), allocatable :: fmx(:), fmn(:), rfmx(:), rfmn(:), r2fmx(:), r2fmn(:)
    integer(kind=8), allocatable :: n2mx(:), n2mn(:), isel(:), dfmx(:), dfmn(:)
    aster_logical, allocatable :: vtrk(:)
    real(kind=8), pointer :: coor(:) => null()
    real(kind=8) :: wvoie, alpts, alpudl, betaq
! - governing load arrangements on lines (DETAIL='OUI'): equivalent nodal
!   forces at the abscissae of the line, lever rule for the axles and exact
!   integrals of the hat functions for uniform loads, COEF included
    character(len=16), parameter :: nompd(5) = (/'EXTREMUM        ', 'RANG            ', &
                                                 'ABSC            ', 'FORCE           ', &
                                                 'ORDONNEE        '/)
    character(len=3), parameter :: typpd(5) = (/'K8 ', 'I  ', 'R  ', 'R  ', 'R  '/)
    character(len=8) :: kdet
    aster_logical :: ldetail
    real(kind=8), allocatable :: fdmx(:), fdmn(:)
! - on a surface of CALC_SURF_INFL: forces on the grid nodes (bilinear shape
!   functions), rank of each grid node in GROUP_NO
    real(kind=8), allocatable :: fsmx(:, :), fsmn(:, :)
    integer(kind=8), allocatable :: rkmap(:)
! - on a line given by a table (CALC_LIGNE_INFL, EFFET: exact between the
!   nodes), the loads at their real positions instead: forces p at x and
!   uniform loads w on [a, b] (kind 1 and 2), of the max (1) and min (2)
    character(len=16), parameter :: nompr(2) = (/'ABSC_FIN        ', 'FORCE_REPARTIE  '/)
    character(len=3), parameter :: typpr(2) = (/'R  ', 'R  '/)
    aster_logical :: ltab, lreal
    integer(kind=8) :: nrec(2)
    integer(kind=8), allocatable :: reck(:, :)
    real(kind=8), allocatable :: reca(:, :), recb(:, :), recw(:, :)
! ----------------------------------------------------------------------
    call jemarq()
    call infmaj()
    call infniv(ifm, niv)
    vi(1) = 0
    vc(1) = dcmplx(0.d0, 0.d0)
    sensk(1) = 'DIRECT'
    sensk(2) = 'INVERSE'
!
    call getres(resu, concep, k16bid)
    call tbcrsd(resu, 'G')
    call tbajpa(resu, nbpara, nompar, typpar)
    kdet = 'NON'
    call getvtx(' ', 'DETAIL', scal=kdet, nbret=nbret)
    ldetail = kdet .eq. 'OUI'
    if (ldetail) call tbajpa(resu, 5_8, nompd, typpd)
!
    call getfac('LIGNE_INFL', nbligne)
    call getfac('SURFACE_INFL', nbsurf)
    call getfac('CHARGE', nbcharge)
    call getfac('VEHICULE', nbveh)
    call getvr8(' ', 'CHAUSSEE', nbval=2, vect=chaus, nbret=nchau)
!
    do iinf = 1, nbligne+nbsurf
        l2d = .false.
        ltab = .false.
        n = 0
        if (iinf .gt. nbligne) then
            call read_surface(iinf-nbligne)
            goto 10
        end if
        il = iinf
!
! ----- Influence line: linear function of the abscissa
!
        call getvid('LIGNE_INFL', 'FONCTION', iocc=il, scal=fonc, nbret=nbret)
        if (nbret .gt. 0) then
            nomlig = fonc(1:8)
            call getvtx('LIGNE_INFL', 'NOM', iocc=il, scal=nomlig, nbret=nbret)
            call jeveuo(fonc//'.PROL', 'L', vk24=prol)
            if (prol(1) (1:8) .ne. 'FONCTION' .or. prol(2) (1:3) .ne. 'LIN' .or. &
                prol(2) (5:7) .ne. 'LIN') then
                call utmess('F', 'TRAFIC_2', sk=fonc(1:8))
            end if
            call jelira(fonc//'.VALE', 'LONMAX', nval)
            n = nval/2
            if (n .lt. 2) then
                call utmess('F', 'TRAFIC_3', sk=fonc(1:8))
            end if
            call jeveuo(fonc//'.VALE', 'L', vr=vale)
            allocate (xil(n), yil(n))
            xil(1:n) = vale(1:n)
            yil(1:n) = vale(n+1:2*n)
        else
! --------- column of a table (CALC_LIGNE_INFL, EFFET) against ABSC: a
!           repeated abscissa carries the two limits of a jump
            ltab = .true.
            call getvid('LIGNE_INFL', 'TABLE', iocc=il, scal=tabinf, nbret=nbret)
            call getvtx('LIGNE_INFL', 'NOM_PARA', iocc=il, scal=npinf, nbret=nbret)
            nomlig = npinf
            call getvtx('LIGNE_INFL', 'NOM', iocc=il, scal=nomlig, nbret=nbret)
            call tbexve(tabinf, 'ABSC', '&&OP0182.TABX', 'V', n, typx)
            call tbexve(tabinf, npinf, '&&OP0182.TABY', 'V', nty, typy)
            if (typx(1:1) .ne. 'R' .or. typy(1:1) .ne. 'R' .or. nty .ne. n) then
                call utmess('F', 'TRAFIC_19', nk=2, valk=[tabinf, npinf(1:8)])
            end if
            if (n .lt. 2) call utmess('F', 'TRAFIC_3', sk=tabinf)
            call jeveuo('&&OP0182.TABX', 'L', vr=tvx)
            call jeveuo('&&OP0182.TABY', 'L', vr=tvy)
            allocate (xil(n), yil(n))
            xil(1:n) = tvx(1:n)
            yil(1:n) = tvy(1:n)
            call jedetr('&&OP0182.TABX')
            call jedetr('&&OP0182.TABY')
            do i = 2, n
                if (xil(i) .lt. xil(i-1)) call utmess('F', 'TRAFIC_19', nk=2, &
                                                      valk=[tabinf, npinf(1:8)])
            end do
        end if
        call sign_areas(n, xil, yil, apos, aneg)
        allocate (cum(n))
        cum(1) = 0.d0
        do i = 2, n
            cum(i) = cum(i-1)+0.5d0*(xil(i)-xil(i-1))*(yil(i)+yil(i-1))
        end do
!
! ----- Transverse distribution: separable surface eta(x, y) = IL(x) K(y)
!
        call getvr8('LIGNE_INFL', 'Y_TRANS', iocc=il, nbval=0, nbret=nk)
        call getvr8('LIGNE_INFL', 'Y_POUTRE', iocc=il, nbval=0, nbret=npou)
        nk = abs(nk)
        npou = abs(npou)
        if (nk .gt. 0) then
            call getvr8('LIGNE_INFL', 'COEF_TRANS', iocc=il, nbval=0, nbret=nbret)
            if (abs(nbret) .ne. nk .or. nk .lt. 2) call utmess('F', 'TRAFIC_9', sk=nomlig)
            ny = nk
            allocate (gy(ny), kt(ny))
            call getvr8('LIGNE_INFL', 'Y_TRANS', iocc=il, nbval=nk, vect=gy, nbret=nbret)
            call getvr8('LIGNE_INFL', 'COEF_TRANS', iocc=il, nbval=nk, vect=kt, nbret=nbret)
            do j = 2, ny
                if (gy(j) .le. gy(j-1)) call utmess('F', 'TRAFIC_9', sk=nomlig)
            end do
            l2d = .true.
        else if (npou .gt. 0) then
! --------- Courbon: rigid cross-beams, girders of stiffness w_i at y_i;
!           K_i(y) = w_i (1/W + (y - y_c)(y_i - y_c)/J), linear in y
            if (nchau .eq. 0) call utmess('F', 'TRAFIC_11', sk=nomlig)
            allocate (ypou(npou), wpou(npou))
            call getvr8('LIGNE_INFL', 'Y_POUTRE', iocc=il, nbval=npou, vect=ypou, nbret=nbret)
            wpou(:) = 1.d0
            call getvr8('LIGNE_INFL', 'RIGI_POUTRE', iocc=il, nbval=0, nbret=nbret)
            if (nbret .ne. 0) then
                if (abs(nbret) .ne. npou) call utmess('F', 'TRAFIC_9', sk=nomlig)
                call getvr8('LIGNE_INFL', 'RIGI_POUTRE', iocc=il, nbval=npou, vect=wpou, &
                            nbret=nbret)
            end if
            call getvis('LIGNE_INFL', 'NUME_POUTRE', iocc=il, scal=ipou, nbret=nbret)
            if (ipou .gt. npou) call utmess('F', 'TRAFIC_9', sk=nomlig)
            wsum = sum(wpou)
            ycen = sum(wpou*ypou)/wsum
            sumk = sum(wpou*(ypou-ycen)**2)
            ny = 2
            allocate (gy(ny), kt(ny))
            gy(1:2) = chaus(1:2)
            do j = 1, 2
                kt(j) = wpou(ipou)*(1.d0/wsum+(gy(j)-ycen)*(ypou(ipou)-ycen)/sumk)
            end do
            deallocate (ypou, wpou)
            l2d = .true.
        end if
        if (l2d) then
            nx = n
            allocate (gx(nx), eta(nx, ny))
            gx(1:nx) = xil(1:n)
            do j = 1, ny
                eta(1:nx, j) = yil(1:n)*kt(j)
            end do
            deallocate (kt)
        end if
10      continue
        lreal = ldetail .and. ltab .and. .not. l2d
        if (l2d) then
            cy0 = gy(1)
            cy1 = gy(ny)
            if (nchau .ne. 0) then
                cy0 = chaus(1)
                cy1 = chaus(2)
            end if
            apos = surf_sign_integral(nx, ny, gx, gy, eta, 1.d0, gx(1), gx(nx), cy0, cy1)
            aneg = surf_sign_integral(nx, ny, gx, gy, eta, -1.d0, gx(1), gx(nx), cy0, cy1)
        end if
!
        do ic = 1, nbcharge
            call getvtx('CHARGE', 'NOM', iocc=ic, scal=nomcha, nbret=nbret)
            q = 0.d0
            call getvr8('CHARGE', 'REPARTIE', iocc=ic, scal=q, nbret=nbret)
            coef = 1.d0
            call getvr8('CHARGE', 'COEF', iocc=ic, scal=coef, nbret=nbret)
            modele = ' '
            call getvtx('CHARGE', 'MODELE', iocc=ic, scal=modele, nbret=nbret)
            call getvr8('CHARGE', 'ABSC_ESSIEU', iocc=ic, nbval=0, nbret=nax)
            nax = abs(nax)
            call getvr8('CHARGE', 'CHARGE_ESSIEU', iocc=ic, nbval=0, nbret=nbret)
            if (abs(nbret) .ne. nax) then
                call utmess('F', 'TRAFIC_1', sk=nomcha)
            end if
            call getvr8('CHARGE', 'ABSC_SEGMENT', iocc=ic, nbval=0, nbret=nseg)
            nseg = abs(nseg)
            call getvr8('CHARGE', 'LONG_SEGMENT', iocc=ic, nbval=0, nbret=nb1)
            call getvr8('CHARGE', 'INTENSITE_SEGMENT', iocc=ic, nbval=0, nbret=nb2)
            if (abs(nb1) .ne. nseg .or. abs(nb2) .ne. nseg) then
                call utmess('F', 'TRAFIC_4', sk=nomcha)
            end if
            if (modele .eq. 'LM1') then
! ------------- EN 1991-2 LM1, one lane: tandem alpha_Q Q_ik (two axles 1.2 m
!               apart, lanes 1 to 3) and UDL alpha_q q_ik w_l
                call getvis('CHARGE', 'RANG_VOIE', iocc=ic, scal=rang, nbret=nbret)
                call getvr8('CHARGE', 'LARGEUR_VOIE', iocc=ic, scal=wvoie, nbret=nbret)
                alpts = 1.d0
                alpudl = 1.d0
                call getvr8('CHARGE', 'ALPHA_TS', iocc=ic, scal=alpts, nbret=nbret)
                call getvr8('CHARGE', 'ALPHA_UDL', iocc=ic, scal=alpudl, nbret=nbret)
                classe = 0
                call getvis('CHARGE', 'CLASSE_TRAFIC', iocc=ic, scal=classe, nbret=nbret)
                if (classe .gt. 0) then
                    alpts = alphats(min(rang, 3_8), classe)
                    alpudl = alphaudl(min(rang, 2_8), classe)
                end if
                nax = 0
                if (rang .le. 3) nax = 2
                if (rang .eq. 1) then
                    q = alpudl*q1k*wvoie
                else
                    q = alpudl*qik*wvoie
                end if
            else if (modele .eq. 'LM2') then
! ------------- EN 1991-2 LM2: single axle beta_Q Q_ak
                betaq = 1.d0
                call getvr8('CHARGE', 'BETA_Q', iocc=ic, scal=betaq, nbret=nbret)
                classe = 0
                call getvis('CHARGE', 'CLASSE_TRAFIC', iocc=ic, scal=classe, nbret=nbret)
                if (classe .gt. 0) betaq = 0.8d0
                nax = 1
            else if (modele .eq. 'BC' .or. modele .eq. 'BT' .or. modele .eq. 'A_L') then
                call getvis('CHARGE', 'CLASSE_PONT', iocc=ic, scal=clpont, nbret=nbret)
                nfile = 1
                if (modele .eq. 'A_L') then
                    call getvis('CHARGE', 'NB_VOIE_CHARGEE', iocc=ic, scal=nfile, nbret=nbret)
                else
                    call getvis('CHARGE', 'NB_FILE', iocc=ic, scal=nfile, nbret=nbret)
                end if
                if (clpont .ge. 2 .and. nfile .gt. 2) then
                    call utmess('F', 'TRAFIC_6', sk=nomcha)
                end if
            end if
            nomveh = ' '
            call getvtx('CHARGE', 'VEHICULE', iocc=ic, scal=nomveh, nbret=nbret)
            lveh = nbret .gt. 0 .or. modele .eq. 'BC' .or. modele .eq. 'BT' .or. &
                   modele .eq. 'MC120' .or. (l2d .and. modele .eq. 'LM2')
            lrail = modele .eq. 'LM71' .or. modele .eq. 'SW0' .or. modele .eq. 'SW2'
            if (l2d .and. modele .eq. ' ' .and. nax+nseg .gt. 0) then
                call utmess('F', 'TRAFIC_12', sk=nomcha)
            end if
            if (l2d .and. (modele .eq. 'LM1' .or. modele .eq. 'LM2')) then
! ------------- on a surface the EN models are placed as a whole (lmx_surface)
                nax = 0
                q = 0.d0
            end if
!
! --------- Convoy of axles
!
            emax = 0.d0
            emin = 0.d0
            lmax = .false.
            lmin = .false.
            rmax = 0.d0
            rmin = 0.d0
            smax = ' '
            smin = ' '
            l2max = .false.
            l2min = .false.
            lal = .false.
            r2max = 0.d0
            r2min = 0.d0
            lordmx = .false.
            lordmn = .false.
            kmx = 0
            kmn = 0
            ordmax = 0.d0
            ordmin = 0.d0
            if (lveh) then
                call get_vehicle(ic)
                if (l2d) then
                    call vehicle_surface()
                else
                    call vehicle_line()
                end if
                deallocate (vd, vp, vg, vil, vit, vtrk, coefs, ile, ite)
            end if
            if (l2d .and. modele .eq. 'LM1') call lm1_surface()
            if (lrail) then
                if (l2d) then
                    call rail_surface()
                else
                    call rail_line()
                end if
            end if
            if (l2d .and. modele .eq. 'A_L') then
                call al_surface()
            else if (modele .eq. 'A_L') then
! ------------- Fascicule 61 A(l), per lane: max(a1 A(l), 4 - 0.002 l kN/m2) a2 v
!               = (...) v0 [N/m], on the worst set of zones of each sign
                lal = .true.
                if (ldetail) then
                    call detail_alloc()
                    call al_extreme(n, xil, yil, 1_8, fa1(min(nfile, 5_8), clpont), &
                                    fv0(clpont), emax, lchmax, isl=1_8)
                    call al_extreme(n, xil, yil, -1_8, fa1(min(nfile, 5_8), clpont), &
                                    fv0(clpont), emin, lchmin, isl=2_8)
                else
                    call al_extreme(n, xil, yil, 1_8, fa1(min(nfile, 5_8), clpont), &
                                    fv0(clpont), emax, lchmax)
                    call al_extreme(n, xil, yil, -1_8, fa1(min(nfile, 5_8), clpont), &
                                    fv0(clpont), emin, lchmin)
                end if
            end if
            if (nax+nseg .gt. 0) then
                allocate (dax(max(nax, 1_8)), pax(max(nax, 1_8)))
                allocate (sseg(max(nseg, 1_8)), lseg(max(nseg, 1_8)), wseg(max(nseg, 1_8)))
                if (modele .eq. 'LM1') then
                    dax(1) = 0.d0
                    dax(2) = 1.2d0
                    pax(1:2) = alpts*qtsk(rang)
                else if (modele .eq. 'LM2') then
                    dax(1) = 0.d0
                    pax(1) = betaq*qak
                else if (nax .gt. 0) then
                    call getvr8('CHARGE', 'ABSC_ESSIEU', iocc=ic, nbval=nax, vect=dax, &
                                nbret=nbret)
                    call getvr8('CHARGE', 'CHARGE_ESSIEU', iocc=ic, nbval=nax, vect=pax, &
                                nbret=nbret)
                end if
                if (nseg .gt. 0) then
                    call getvr8('CHARGE', 'ABSC_SEGMENT', iocc=ic, nbval=nseg, vect=sseg, &
                                nbret=nbret)
                    call getvr8('CHARGE', 'LONG_SEGMENT', iocc=ic, nbval=nseg, vect=lseg, &
                                nbret=nbret)
                    call getvr8('CHARGE', 'INTENSITE_SEGMENT', iocc=ic, nbval=nseg, &
                                vect=wseg, nbret=nbret)
                end if
                call getvtx('CHARGE', 'SENS', iocc=ic, scal=sens, nbret=nbret)
                do idir = 1, 2
                    if (idir .eq. 1 .and. sens .eq. 'INVERSE') cycle
                    if (idir .eq. 2 .and. sens .eq. 'DIRECT') cycle
                    if (idir .eq. 2) call mirror(nax, dax, nseg, sseg, lseg)
                    call convoy_extremes(n, xil, yil, cum, nax, dax, pax, nseg, sseg, &
                                         lseg, wseg, rmax, rmin, emax, emin, lmax, &
                                         lmin, sensk(idir), smax, smin)
                    if (idir .eq. 2) call mirror(nax, dax, nseg, sseg, lseg)
                end do
                if (ldetail .and. .not. l2d) then
                    call detail_alloc()
                    if (lmax) call place_convoy(1_8, rmax, smax)
                    if (lmin) call place_convoy(2_8, rmin, smin)
                end if
                deallocate (dax, pax, sseg, lseg, wseg)
            end if
!
! --------- Store the row
!
            nbput = 0
            nbput = nbput+1
            putpar(nbput) = nompar(1)
            nbput = nbput+1
            putpar(nbput) = nompar(2)
            vk(1) = nomlig
            vk(2) = nomcha
            ipar = 0
            nbput = nbput+1
            putpar(nbput) = nompar(3)
            ipar = ipar+1
            vr(ipar) = coef*(emax+q*apos)
            if (lmax) then
                nbput = nbput+1
                putpar(nbput) = nompar(4)
                ipar = ipar+1
                vr(ipar) = rmax
            end if
            nbput = nbput+1
            putpar(nbput) = nompar(6)
            ipar = ipar+1
            vr(ipar) = coef*(emin+q*aneg)
            if (lmin) then
                nbput = nbput+1
                putpar(nbput) = nompar(7)
                ipar = ipar+1
                vr(ipar) = rmin
            end if
            if (l2max) then
                nbput = nbput+1
                putpar(nbput) = nompar(9)
                ipar = ipar+1
                vr(ipar) = r2max
            end if
            if (l2min) then
                nbput = nbput+1
                putpar(nbput) = nompar(10)
                ipar = ipar+1
                vr(ipar) = r2min
            end if
            if (lordmx) then
                nbput = nbput+1
                putpar(nbput) = nompar(13)
                ipar = ipar+1
                vr(ipar) = ordmax
                nbput = nbput+1
                putpar(nbput) = nompar(15)
                vi(1) = kmx
            end if
            if (lordmn) then
                nbput = nbput+1
                putpar(nbput) = nompar(14)
                ipar = ipar+1
                vr(ipar) = ordmin
                nbput = nbput+1
                putpar(nbput) = nompar(16)
                if (lordmx) then
                    vi(2) = kmn
                else
                    vi(1) = kmn
                end if
            end if
            if (lal) then
                nbput = nbput+1
                putpar(nbput) = nompar(11)
                ipar = ipar+1
                vr(ipar) = lchmax
                nbput = nbput+1
                putpar(nbput) = nompar(12)
                ipar = ipar+1
                vr(ipar) = lchmin
            end if
            i = 2
            if (lmax) then
                nbput = nbput+1
                putpar(nbput) = nompar(5)
                i = i+1
                vk(i) = smax
            end if
            if (lmin) then
                nbput = nbput+1
                putpar(nbput) = nompar(8)
                i = i+1
                vk(i) = smin
            end if
            call tbajli(resu, nbput, putpar, vi, vr, vc, vk, 0_8)
            if (niv .ge. 2) then
                write (ifm, '(A,1X,A,1X,A,2(1X,ES14.6))') 'CALC_TRAFIC', nomlig(1:16), &
                    nomcha(1:16), coef*(emax+q*apos), coef*(emin+q*aneg)
            end if
            if (ldetail .and. .not. l2d) call put_detail()
            if (ldetail .and. l2d) call put_detail_surface()
        end do
        if (allocated(xil)) deallocate (xil, yil, cum)
        if (allocated(gx)) deallocate (gx, gy, eta)
        if (allocated(rkmap)) deallocate (rkmap)
    end do
!
    call jedema()
!
contains
!
! ----------------------------------------------------------------------
! Influence surface from CALC_SURF_INFL: function of the rank of the loaded
! node in GROUP_NO; the nodes must form a grid in plan (global X along, Y
! across), each grid point once
!
    subroutine read_surface(is)
        integer(kind=8), intent(in) :: is
        integer(kind=8) :: k, ino, nn, i0, j0, nu
        real(kind=8), allocatable :: xs(:), ys(:)
        integer(kind=8), allocatable :: fill(:)
        integer(kind=8), pointer :: grp(:) => null()
        integer(kind=8) :: vali(2)
        call getvid('SURFACE_INFL', 'FONCTION', iocc=is, scal=fonc, nbret=nbret)
        nomlig = fonc(1:8)
        call getvtx('SURFACE_INFL', 'NOM', iocc=is, scal=nomlig, nbret=nbret)
        call getvid('SURFACE_INFL', 'MAILLAGE', iocc=is, scal=mailla, nbret=nbret)
        call getvtx('SURFACE_INFL', 'GROUP_NO', iocc=is, scal=grno, nbret=nbret)
        call jeveuo(fonc//'.PROL', 'L', vk24=prol)
        if (prol(1) (1:8) .ne. 'FONCTION' .or. prol(2) (1:3) .ne. 'LIN' .or. &
            prol(2) (5:7) .ne. 'LIN') then
            call utmess('F', 'TRAFIC_2', sk=fonc(1:8))
        end if
        call jelira(fonc//'.VALE', 'LONMAX', nval)
        nn = nval/2
        call jeveuo(fonc//'.VALE', 'L', vr=vale)
        call jeexin(jexnom(mailla//'.GROUPENO', grno), iret)
        if (iret .eq. 0) call utmess('F', 'TRAFIC_7', sk=grno)
        call jelira(jexnom(mailla//'.GROUPENO', grno), 'LONUTI', nbno)
        if (nn .ne. nbno) then
            vali(1) = nn
            vali(2) = nbno
            call utmess('F', 'TRAFIC_8', sk=fonc(1:8), ni=2, vali=vali)
        end if
        call jeveuo(jexnom(mailla//'.GROUPENO', grno), 'L', vi=grp)
        call jeveuo(mailla//'.COORDO    .VALE', 'L', vr=coor)
        allocate (xs(nbno), ys(nbno))
        do ino = 1, nbno
            xs(ino) = coor(3*(grp(ino)-1)+1)
            ys(ino) = coor(3*(grp(ino)-1)+2)
        end do
        ext = max(maxval(xs)-minval(xs), maxval(ys)-minval(ys), 1.d0)
        tol = 1.d-6*ext
        allocate (gx(nbno), gy(nbno))
        gx(:) = xs(:)
        gy(:) = ys(:)
        call merge_close(nbno, gx, tol, nx)
        call merge_close(nbno, gy, tol, ny)
        if (nx*ny .ne. nbno .or. nx .lt. 2 .or. ny .lt. 2) call utmess('F', 'TRAFIC_7', sk=grno)
        allocate (eta(nx, ny), fill(nx*ny), rkmap(nx*ny))
        fill(:) = 0
        do k = 1, nn
            ino = nint(vale(k))
            if (ino .lt. 1 .or. ino .gt. nbno) then
                vali(1) = nn
                vali(2) = nbno
                call utmess('F', 'TRAFIC_8', sk=fonc(1:8), ni=2, vali=vali)
            end if
            i0 = nearest_idx(nx, gx, xs(ino))
            j0 = nearest_idx(ny, gy, ys(ino))
            if (abs(gx(i0)-xs(ino)) .gt. tol .or. abs(gy(j0)-ys(ino)) .gt. tol) then
                call utmess('F', 'TRAFIC_7', sk=grno)
            end if
            nu = i0+nx*(j0-1)
            if (fill(nu) .ne. 0) call utmess('F', 'TRAFIC_7', sk=grno)
            fill(nu) = 1
            rkmap(nu) = ino
            eta(i0, j0) = vale(nn+k)
        end do
        deallocate (xs, ys, fill)
        l2d = .true.
    end subroutine read_surface
!
    subroutine merge_close(nv, v, tl, nu)
        integer(kind=8), intent(in) :: nv
        real(kind=8), intent(inout) :: v(nv)
        real(kind=8), intent(in) :: tl
        integer(kind=8), intent(out) :: nu
        integer(kind=8) :: k, m
        m = nv
        call sort_unique(m, v)
        nu = 1
        do k = 2, m
            if (v(k)-v(nu) .gt. tl) then
                nu = nu+1
                v(nu) = v(k)
            end if
        end do
    end subroutine merge_close
!
    function nearest_idx(nv, v, xx) result(k)
        integer(kind=8), intent(in) :: nv
        real(kind=8), intent(in) :: v(nv), xx
        integer(kind=8) :: k, i
        k = 1
        do i = 2, nv
            if (abs(v(i)-xx) .lt. abs(v(k)-xx)) k = i
        end do
    end function nearest_idx
!
! ----------------------------------------------------------------------
! Vehicle of the CHARGE occurrence ic: Fascicule 61 Bc, Bt, Mc120 (axle
! abscissae from the front of the vehicle, wheels, footprints, length in a
! file, width of a file, vehicles per file and coefficients bc / bt by the
! number of loaded files) or a VEHICULE of the user
!
    subroutine get_vehicle(ic)
        integer(kind=8), intent(in) :: ic
        integer(kind=8) :: iv, k
        character(len=16) :: nomv
        character(len=3) :: front
        empr = 'NON'
        call getvtx('CHARGE', 'EMPREINTE', iocc=ic, scal=empr, nbret=nbret)
! ----- Fascicule 61: homologous Bc trucks and Bt tandems abreast (art. 5.2, 5.3)
        lfront = modele .eq. 'BC' .or. modele .eq. 'BT'
        if (modele .eq. 'LM2') then
! --------- EN 1991-2 4.3.3: one axle beta_Q Q_ak, wheels 2.00 m apart, contact
!           surfaces 0.35 x 0.60 m, anywhere on the carriageway
            vnax = 1
            call alloc_vehicle()
            vd(1) = 0.175d0
            vp(1) = betaq*qak
            vg(1) = 2.d0
            vil(1) = 0.35d0
            vit(1) = 0.6d0
            pitch = 0.35d0
            wveh = 2.6d0
            mfile = 1
            ncoef = 1
            allocate (coefs(ncoef))
            coefs(1) = 1.d0
        else if (modele .eq. 'BC') then
            vnax = 3
            call alloc_vehicle()
            vd(1:3) = (/2.25d0, 6.75d0, 8.25d0/)
            vp(1:3) = (/6.d0*tf, 12.d0*tf, 12.d0*tf/)
            vg(:) = 2.d0
            vil(1:3) = (/0.2d0, 0.25d0, 0.25d0/)
            vit(1:3) = vil(1:3)
            pitch = 10.5d0
            wveh = 2.5d0
            mfile = 2
            ncoef = 2
            if (clpont .eq. 1) ncoef = 5
            allocate (coefs(ncoef))
            coefs(1:ncoef) = fbc(1:ncoef, clpont)
        else if (modele .eq. 'BT') then
            vnax = 2
            call alloc_vehicle()
            vd(1:2) = (/0.675d0, 2.025d0/)
            vp(:) = 16.d0*tf
            vg(:) = 2.d0
            vil(:) = 0.25d0
            vit(:) = 0.6d0
            pitch = 2.7d0
            wveh = 3.d0
            mfile = 1
            ncoef = 2
            allocate (coefs(ncoef))
            coefs(:) = fbt(clpont)
        else if (modele .eq. 'MC120') then
! --------- two tracks of 6.10 x 1.00 m, 3.30 m apart, 110 t; vehicles of a
!           file at least 30.50 m apart
            vnax = 1
            call alloc_vehicle()
            vd(1) = 3.05d0
            vp(1) = 110.d0*tf
            vg(1) = 3.3d0
            vil(1) = 6.1d0
            vit(1) = 1.d0
            vtrk(1) = .true.
            pitch = 36.6d0
            wveh = 4.3d0
            mfile = 10
            ncoef = 1
            allocate (coefs(ncoef))
            coefs(1) = 1.d0
        else
            iv = 0
            do k = 1, nbveh
                call getvtx('VEHICULE', 'NOM', iocc=k, scal=nomv, nbret=nbret)
                if (nomv .eq. nomveh) iv = k
            end do
            if (iv .eq. 0) call utmess('F', 'TRAFIC_15', sk=nomveh)
            call getvr8('VEHICULE', 'ABSC_ESSIEU', iocc=iv, nbval=0, nbret=vnax)
            vnax = abs(vnax)
            call getvr8('VEHICULE', 'CHARGE_ESSIEU', iocc=iv, nbval=0, nbret=nbret)
            if (abs(nbret) .ne. vnax) call utmess('F', 'TRAFIC_16', sk=nomveh)
            call alloc_vehicle()
            call getvr8('VEHICULE', 'ABSC_ESSIEU', iocc=iv, nbval=vnax, vect=vd, nbret=nbret)
            call getvr8('VEHICULE', 'CHARGE_ESSIEU', iocc=iv, nbval=vnax, vect=vp, nbret=nbret)
            call opt_list(iv, 'ECART_ROUE', vg)
            call opt_list(iv, 'IMPACT_LONG', vil)
            call opt_list(iv, 'IMPACT_TRANS', vit)
            pitch = maxval(vd+0.5d0*vil)
            call getvr8('VEHICULE', 'LONGUEUR', iocc=iv, scal=pitch, nbret=nbret)
            wveh = maxval(vg+vit)
            call getvr8('VEHICULE', 'LARGEUR', iocc=iv, scal=wveh, nbret=nbret)
            mfile = 1
            call getvis('VEHICULE', 'NB_PAR_FILE', iocc=iv, scal=mfile, nbret=nbret)
            front = 'NON'
            call getvtx('VEHICULE', 'DE_FRONT', iocc=iv, scal=front, nbret=nbret)
            lfront = front .eq. 'OUI'
            call getvr8('VEHICULE', 'COEF_FILE', iocc=iv, nbval=0, nbret=ncoef)
            ncoef = abs(ncoef)
            if (ncoef .eq. 0) then
                ncoef = 1
                allocate (coefs(1))
                coefs(1) = 1.d0
            else
                allocate (coefs(ncoef))
                call getvr8('VEHICULE', 'COEF_FILE', iocc=iv, nbval=ncoef, vect=coefs, &
                            nbret=nbret)
            end if
        end if
! ----- number of loaded files: given (coefficient on a line, maximum on a
!       surface) or all those of the coefficient table on a surface
        nfgiven = 0
        nfile = 1
        call getvis('CHARGE', 'NB_FILE', iocc=ic, scal=k, nbret=nbret)
        if (nbret .gt. 0) then
            nfile = k
            nfgiven = 1
        end if
        if (nfile .gt. ncoef) call utmess('F', 'TRAFIC_13', sk=nomcha, si=ncoef)
! ----- footprints taken into account (tracks always)
        do k = 1, vnax
            ile(k) = 0.d0
            ite(k) = 0.d0
            if (empr .eq. 'OUI' .or. vtrk(k)) then
                ile(k) = vil(k)
                ite(k) = vit(k)
            end if
        end do
    end subroutine get_vehicle
!
    subroutine alloc_vehicle()
        allocate (vd(vnax), vp(vnax), vg(vnax), vil(vnax), vit(vnax), vtrk(vnax))
        allocate (ile(vnax), ite(vnax))
        vg(:) = 0.d0
        vil(:) = 0.d0
        vit(:) = 0.d0
        vtrk(:) = .false.
    end subroutine alloc_vehicle
!
! - optional per-axle list of VEHICULE: none (0), one value for all axles, or
!   one per axle
    subroutine opt_list(iv, key, v)
        integer(kind=8), intent(in) :: iv
        character(len=*), intent(in) :: key
        real(kind=8), intent(inout) :: v(vnax)
        integer(kind=8) :: nv
        real(kind=8) :: v1
        call getvr8('VEHICULE', key, iocc=iv, nbval=0, nbret=nv)
        nv = abs(nv)
        if (nv .eq. 0) then
            v(:) = 0.d0
        else if (nv .eq. 1) then
            call getvr8('VEHICULE', key, iocc=iv, scal=v1, nbret=nbret)
            v(:) = v1
        else if (nv .eq. vnax) then
            call getvr8('VEHICULE', key, iocc=iv, nbval=vnax, vect=v, nbret=nbret)
        else
            call utmess('F', 'TRAFIC_16', sk=nomveh)
        end if
    end subroutine opt_list
!
! ----------------------------------------------------------------------
! Vehicle on an influence line: one file, the axle loads on the line,
! times the coefficient of NB_FILE loaded files
!
    subroutine vehicle_line()
        integer(kind=8) :: kd, kdmx, kdmn, nbmx, nbmn
        real(kind=8), allocatable :: bmx(:), bmn(:)
        allocate (h(n, vnax), dd(vnax), pmx(mfile), pmn(mfile), bmx(mfile), bmn(mfile))
        kdmx = 1
        kdmn = 1
        nbmx = 0
        nbmn = 0
        do a = 1, vnax
            h(1:n, a) = vp(a)*yil(1:n)
        end do
        call getvtx('CHARGE', 'SENS', iocc=ic, scal=sens, nbret=nbret)
        do kd = 1, 2
            if (kd .eq. 1 .and. sens .eq. 'INVERSE') cycle
            if (kd .eq. 2 .and. sens .eq. 'DIRECT') cycle
            dd(:) = vd(:)
            if (kd .eq. 2) dd(:) = -vd(:)
            call veh_file_extremes(n, xil, h, vnax, dd, ile, mfile, pitch, e1, e2, nmx, pmx, &
                                   nmn, pmn)
            if (e1 .gt. emax) then
                emax = e1
                rmax = pmx(1)
                smax = sensk(kd)
                lmax = .true.
                l2max = nmx .ge. 2
                if (l2max) r2max = pmx(2)
                kdmx = kd
                nbmx = nmx
                bmx(1:nmx) = pmx(1:nmx)
            end if
            if (e2 .lt. emin) then
                emin = e2
                rmin = pmn(1)
                smin = sensk(kd)
                lmin = .true.
                l2min = nmn .ge. 2
                if (l2min) r2min = pmn(2)
                kdmn = kd
                nbmn = nmn
                bmn(1:nmn) = pmn(1:nmn)
            end if
        end do
        cveh = coefs(nfile)
        emax = cveh*emax
        emin = cveh*emin
        if (ldetail) then
            call detail_alloc()
            call place_vehicles(1_8, nbmx, bmx, kdmx, cveh)
            call place_vehicles(2_8, nbmn, bmn, kdmn, cveh)
        end if
        deallocate (h, dd, pmx, pmn, bmx, bmn)
    end subroutine vehicle_line
!
! - nodal forces of nb vehicles of the current model, references r(:), in the
!   direction kd (axle offsets -d when INVERSE), times c
    subroutine place_vehicles(isl, nb, r, kd, c)
        integer(kind=8), intent(in) :: isl, nb, kd
        real(kind=8), intent(in) :: r(*), c
        integer(kind=8) :: k, a
        real(kind=8) :: xa
        do k = 1, nb
            do a = 1, vnax
                xa = r(k)+vd(a)
                if (kd .eq. 2) xa = r(k)-vd(a)
                if (ile(a) .gt. 0.d0) then
                    call det_uniform(isl, xa-0.5d0*ile(a), xa+0.5d0*ile(a), c*vp(a)/ile(a))
                else
                    call det_point(isl, xa, c*vp(a))
                end if
            end do
        end do
    end subroutine place_vehicles
!
! - detail arrays of the current line and load, zero at first use
    subroutine detail_alloc()
        if (allocated(fdmx)) return
        allocate (fdmx(n), fdmn(n))
        fdmx = 0.d0
        fdmn = 0.d0
        nrec(:) = 0
        if (lreal .and. .not. allocated(reck)) then
            allocate (reck(16, 2), reca(16, 2), recb(16, 2), recw(16, 2))
        end if
    end subroutine detail_alloc
!
! - force p at x of the extremum isl (1 max, 2 min): lever rule on the
!   abscissae of the line, and kept at its position on a table line
    subroutine det_point(isl, x, p)
        integer(kind=8), intent(in) :: isl
        real(kind=8), intent(in) :: x, p
        if (isl .eq. 1) then
            call add_point(n, xil, fdmx, x, p)
        else
            call add_point(n, xil, fdmn, x, p)
        end if
        if (lreal .and. x .ge. xil(1) .and. x .le. xil(n)) call record(isl, 1_8, x, x, p)
    end subroutine det_point
!
! - uniform load w on [a, b] of the extremum isl, the part on the line
    subroutine det_uniform(isl, a, b, w)
        integer(kind=8), intent(in) :: isl
        real(kind=8), intent(in) :: a, b, w
        real(kind=8) :: u, v
        if (isl .eq. 1) then
            call add_uniform(n, xil, fdmx, a, b, w)
        else
            call add_uniform(n, xil, fdmn, a, b, w)
        end if
        u = max(a, xil(1))
        v = min(b, xil(n))
        if (lreal .and. v-u .gt. 1.d-12*(xil(n)-xil(1))) call record(isl, 2_8, u, v, w)
    end subroutine det_uniform
!
    subroutine record(isl, kind, a, b, w)
        integer(kind=8), intent(in) :: isl, kind
        real(kind=8), intent(in) :: a, b, w
        integer(kind=8), allocatable :: ti(:, :)
        real(kind=8), allocatable :: tr(:, :)
        integer(kind=8) :: m
        if (w .eq. 0.d0) return
! ----- a uniform load continuing the previous one of the same intensity
        m = nrec(isl)
        if (kind .eq. 2 .and. m .gt. 0) then
            if (reck(m, isl) .eq. 2 .and. recw(m, isl) .eq. w .and. &
                abs(recb(m, isl)-a) .le. 1.d-12*(xil(n)-xil(1))) then
                recb(m, isl) = b
                return
            end if
        end if
        m = size(reck, 1)
        if (nrec(isl) .eq. m) then
            allocate (ti(2*m, 2))
            ti(1:m, :) = reck
            call move_alloc(ti, reck)
            allocate (tr(2*m, 2))
            tr(1:m, :) = reca
            call move_alloc(tr, reca)
            allocate (tr(2*m, 2))
            tr(1:m, :) = recb
            call move_alloc(tr, recb)
            allocate (tr(2*m, 2))
            tr(1:m, :) = recw
            call move_alloc(tr, recw)
        end if
        nrec(isl) = nrec(isl)+1
        reck(nrec(isl), isl) = kind
        reca(nrec(isl), isl) = a
        recb(nrec(isl), isl) = b
        recw(nrec(isl), isl) = w
    end subroutine record
!
! ----------------------------------------------------------------------
! Vehicle on an influence surface: files of width wveh across the
! carriageway [cy0, cy1]. For a file centred at yc, each axle carries its
! wheels at yc -/+ gauge/2 (or one wheel on the axis), a transverse
! footprint averaging the surface across it: the axle line along x is then
! exact on the grid abscissae, and the longitudinal search of the file is
! veh_file_extremes (both directions). The file effect is piecewise linear
! in yc on each transverse piece for a fixed longitudinal placement (point
! wheels), so its extremes over yc are at the pieces' ends: where a wheel
! meets a grid line y, or the carriageway edges; these, shifted by
! multiples of the file width, are the candidates of file_set_extremes.
!
    subroutine vehicle_surface()
        integer(kind=8) :: kd, c, i, k, nbase
        real(kind=8) :: dyw
        real(kind=8), allocatable :: base(:)
        wfile = wveh
        if (wfile .le. 0.d0) call utmess('F', 'TRAFIC_14', sk=nomcha)
        ylo = cy0+0.5d0*wfile
        yhi = cy1-0.5d0*wfile
        if (yhi .lt. ylo-1.d-9*max(1.d0, abs(ylo))) call utmess('F', 'TRAFIC_14', sk=nomcha)
        if (yhi .lt. ylo) yhi = ylo
        kmax = ncoef
        if (nfgiven .ne. 0) kmax = nfile
        lfoot = any(ite(:) .gt. 0.d0)
! ----- transverse breakpoints of one file
        nb = 2*ny*vnax*3+2
        allocate (base(2*nb))
        nbase = 0
        do j = 1, ny
            do a = 1, vnax
                nw = 1
                if (vg(a) .gt. 0.d0) nw = 2
                do iw = 1, nw
                    dyw = 0.d0
                    if (nw .eq. 2) dyw = (dble(iw)-1.5d0)*vg(a)
                    call push(base, nbase, gy(j)-dyw)
                    if (ite(a) .gt. 0.d0) then
                        call push(base, nbase, gy(j)-dyw-0.5d0*ite(a))
                        call push(base, nbase, gy(j)-dyw+0.5d0*ite(a))
                    end if
                end do
            end do
        end do
        call push(base, nbase, ylo)
        call push(base, nbase, yhi)
        call sort_unique(nbase, base)
        if (lfoot) then
            nb = nbase
            do i = 2, nb
                call push(base, nbase, 0.5d0*(base(i-1)+base(i)))
            end do
            call sort_unique(nbase, base)
        end if
! ----- shifts by multiples of the file width
        allocate (cand(nbase*(2*kmax-1)))
        nc = 0
        do k = -(kmax-1), kmax-1
            do i = 1, nbase
                yy = base(i)+dble(k)*wfile
                if (yy .lt. ylo-1.d-12*max(1.d0, abs(ylo)) .or. &
                    yy .gt. yhi+1.d-12*max(1.d0, abs(yhi))) cycle
                nc = nc+1
                cand(nc) = min(max(yy, ylo), yhi)
            end do
        end do
        call sort_unique(nc, cand)
        deallocate (base)
        if (lfront .and. kmax .ge. 2) then
            call surface_front()
            deallocate (cand)
            return
        end if
! ----- best file at each candidate
        allocate (fmx(nc), fmn(nc), rfmx(nc), rfmn(nc), r2fmx(nc), r2fmn(nc))
        allocate (n2mx(nc), n2mn(nc), dfmx(nc), dfmn(nc), isel(kmax))
        allocate (h(nx, vnax), col(ny), dd(vnax), pmx(mfile), pmn(mfile))
        allocate (pamx(mfile, nc), pamn(mfile, nc))
        call getvtx('CHARGE', 'SENS', iocc=ic, scal=sens, nbret=nbret)
        do c = 1, nc
            call file_lines(cand(c), h)
            fmx(c) = 0.d0
            fmn(c) = 0.d0
            n2mx(c) = 0
            n2mn(c) = 0
            dfmx(c) = 1
            dfmn(c) = 1
            rfmx(c) = 0.d0
            rfmn(c) = 0.d0
            r2fmx(c) = 0.d0
            r2fmn(c) = 0.d0
            do kd = 1, 2
                if (kd .eq. 1 .and. sens .eq. 'INVERSE') cycle
                if (kd .eq. 2 .and. sens .eq. 'DIRECT') cycle
                dd(:) = vd(:)
                if (kd .eq. 2) dd(:) = -vd(:)
                call veh_file_extremes(nx, gx, h, vnax, dd, ile, mfile, pitch, e1, e2, nmx, &
                                       pmx, nmn, pmn)
                if (e1 .gt. fmx(c)) then
                    fmx(c) = e1
                    n2mx(c) = nmx
                    pamx(1:nmx, c) = pmx(1:nmx)
                    rfmx(c) = pmx(1)
                    if (nmx .ge. 2) r2fmx(c) = pmx(2)
                    dfmx(c) = kd
                end if
                if (e2 .lt. fmn(c)) then
                    fmn(c) = e2
                    n2mn(c) = nmn
                    pamn(1:nmn, c) = pmn(1:nmn)
                    rfmn(c) = pmn(1)
                    if (nmn .ge. 2) r2fmn(c) = pmn(2)
                    dfmn(c) = kd
                end if
            end do
        end do
! ----- best set of files
        call file_set_extremes(nc, cand, fmx, wfile, kmax, coefs, 1.d0, e1, kmx, isel)
        if (kmx .gt. 0 .and. e1 .gt. 0.d0) then
            emax = e1
            idx = isel(1)
            lmax = .true.
            rmax = rfmx(idx)
            smax = sensk(dfmx(idx))
            l2max = n2mx(idx) .ge. 2
            r2max = r2fmx(idx)
            lordmx = .true.
            ordmax = cand(idx)
            if (ldetail) then
                call surf_detail_alloc()
                do k = 1, kmx
                    call place_file(fsmx, cand(isel(k)), n2mx(isel(k)), pamx(1, isel(k)), &
                                    dfmx(isel(k)), coefs(kmx))
                end do
            end if
        else
            kmx = 0
        end if
        call file_set_extremes(nc, cand, fmn, wfile, kmax, coefs, -1.d0, e2, kmn, isel)
        if (kmn .gt. 0 .and. e2 .lt. 0.d0) then
            emin = e2
            idx = isel(1)
            lmin = .true.
            rmin = rfmn(idx)
            smin = sensk(dfmn(idx))
            l2min = n2mn(idx) .ge. 2
            r2min = r2fmn(idx)
            lordmn = .true.
            ordmin = cand(idx)
            if (ldetail) then
                call surf_detail_alloc()
                do k = 1, kmn
                    call place_file(fsmn, cand(isel(k)), n2mn(isel(k)), pamn(1, isel(k)), &
                                    dfmn(isel(k)), coefs(kmn))
                end do
            end if
        else
            kmn = 0
        end if
        if (niv .ge. 2) then
            write (ifm, '(A,1X,A,1X,A,2(1X,A,I3,1X,A,ES14.6))') 'CALC_TRAFIC files', &
                nomlig(1:16), nomcha(1:16), 'MAX', kmx, 'Y1', ordmax, 'MIN', kmn, 'Y1', ordmin
        end if
        deallocate (cand, fmx, fmn, rfmx, rfmn, r2fmx, r2fmn, n2mx, n2mn, dfmx, dfmn, isel)
        deallocate (h, col, dd, pmx, pmn, pamx, pamn)
    end subroutine vehicle_surface
!
! - nodal forces of the nv vehicles of one file centred at yc, references
!   r(:), direction kd, times c: each axle on its wheels (one on the axis
!   without gauge), footprints spread
    subroutine place_file(f, yc, nv, r, kd, c)
        real(kind=8), intent(inout) :: f(nx, ny)
        real(kind=8), intent(in) :: yc, r(*), c
        integer(kind=8), intent(in) :: nv, kd
        integer(kind=8) :: k, a, iw, nw
        real(kind=8) :: xa, dyw
        do k = 1, nv
            do a = 1, vnax
                xa = r(k)+vd(a)
                if (kd .eq. 2) xa = r(k)-vd(a)
                nw = 1
                if (vg(a) .gt. 0.d0) nw = 2
                do iw = 1, nw
                    dyw = 0.d0
                    if (nw .eq. 2) dyw = (dble(iw)-1.5d0)*vg(a)
                    call add_wheel(f, xa, ile(a), yc+dyw, ite(a), c*vp(a)/dble(nw))
                end do
            end do
        end do
    end subroutine place_file
!
! - load p at (x, y), spread uniformly over lx along x and ly across when
!   positive: products of the 1D shape-function integrals of the grid
    subroutine add_wheel(f, x, lx, y, ly, p)
        real(kind=8), intent(inout) :: f(nx, ny)
        real(kind=8), intent(in) :: x, lx, y, ly, p
        real(kind=8), allocatable :: wx(:), wy(:)
        integer(kind=8) :: i2, j2
        allocate (wx(nx), wy(ny))
        wx(:) = 0.d0
        wy(:) = 0.d0
        if (lx .gt. 0.d0) then
            call add_uniform(nx, gx, wx, x-0.5d0*lx, x+0.5d0*lx, 1.d0/lx)
        else
            call add_point(nx, gx, wx, x, 1.d0)
        end if
        if (ly .gt. 0.d0) then
            call add_uniform(ny, gy, wy, y-0.5d0*ly, y+0.5d0*ly, 1.d0/ly)
        else
            call add_point(ny, gy, wy, y, 1.d0)
        end if
        do j2 = 1, ny
            do i2 = 1, nx
                f(i2, j2) = f(i2, j2)+p*wx(i2)*wy(j2)
            end do
        end do
        deallocate (wx, wy)
    end subroutine add_wheel
!
! - EN 1991-2 tandem (two axles 1.2 m apart from the reference r0, reversed
!   for kd0 = 2), axle load pq on two wheels 2 m apart about yc, square
!   contact surfaces of side cl when positive
    subroutine place_tandem(f, r0, kd0, yc, cl, pq)
        real(kind=8), intent(inout) :: f(nx, ny)
        real(kind=8), intent(in) :: r0, yc, cl, pq
        integer(kind=8), intent(in) :: kd0
        integer(kind=8) :: a0, iw0
        real(kind=8) :: xa
        do a0 = 1, 2
            xa = r0+1.2d0*dble(a0-1)
            if (kd0 .eq. 2) xa = r0-1.2d0*dble(a0-1)
            do iw0 = 1, 2
                call add_wheel(f, xa, cl, yc+(dble(iw0)-1.5d0)*2.d0, cl, 0.5d0*pq)
            end do
        end do
    end subroutine place_tandem
!
    subroutine surf_detail_alloc()
        if (allocated(fsmx)) return
        allocate (fsmx(nx, ny), fsmn(nx, ny))
        fsmx = 0.d0
        fsmn = 0.d0
    end subroutine surf_detail_alloc
!
! ----------------------------------------------------------------------
! Axle lines of a file centred at yy: h(i, a) = load of axle a times the
! mean of the surface over its wheels (footprints averaged across), along
! the grid abscissae gx(i)
!
    subroutine file_lines(yy0, hh)
        real(kind=8), intent(in) :: yy0
        real(kind=8), intent(out) :: hh(nx, vnax)
        integer(kind=8) :: i2, a2, iw2, nw2
        real(kind=8) :: dy2, y2, sw2
        real(kind=8), allocatable :: cl(:)
        allocate (cl(ny))
        do i2 = 1, nx
            cl(1:ny) = eta(i2, 1:ny)
            do a2 = 1, vnax
                nw2 = 1
                if (vg(a2) .gt. 0.d0) nw2 = 2
                sw2 = 0.d0
                do iw2 = 1, nw2
                    dy2 = 0.d0
                    if (nw2 .eq. 2) dy2 = (dble(iw2)-1.5d0)*vg(a2)
                    y2 = yy0+dy2
                    if (ite(a2) .gt. 0.d0) then
                        sw2 = sw2+pl_integ(ny, gy, cl, y2-0.5d0*ite(a2), y2+0.5d0*ite(a2))/ite(a2)
                    else
                        sw2 = sw2+pl_eval(ny, gy, cl, y2)
                    end if
                end do
                hh(i2, a2) = vp(a2)*sw2/dble(nw2)
            end do
        end do
        deallocate (cl)
    end subroutine file_lines
!
! ----------------------------------------------------------------------
! Vehicles of the loaded files abreast (Bc, Bt, VEHICULE with DE_FRONT='OUI'):
! one chain of references common to every file, in one direction. The
! candidates of the references are the abscissae where an axle (or a
! footprint end) meets a grid abscissa, shifted by multiples of the pitch;
! those of the file centres are cand. front_extremes enumerates the chains,
! exact for point wheels. With footprints the effect is piecewise quadratic
! in the references: the optimum over the candidates (midpoints of the
! pieces added) is improved by alternating the exact search of the chain
! for the chosen files (veh_file_extremes on the sum of their axle lines,
! vertices of the parabolas included) and the choice of the files for that
! chain, until it no longer improves.
!
    subroutine surface_front()
        integer(kind=8) :: kd, c, i, nr, nrb, k, ns, kq, is2, it, q
        real(kind=8), allocatable :: hall(:, :, :), rb(:), rc(:), tt(:, :), hs(:, :)
        real(kind=8), allocatable :: g(:), ps(:), qmx(:), qmn(:)
        integer(kind=8), allocatable :: is(:), is3(:)
        real(kind=8) :: sg, val, val2, ex1, ex2
        integer(kind=8) :: nq1, nq2, kq2, kdb(2), nsb(2), kqb(2)
        real(kind=8), allocatable :: psb(:, :)
        integer(kind=8), allocatable :: isb(:, :)
        character(len=16) :: sens2
        allocate (psb(mfile, 2), isb(kmax, 2))
        kqb(:) = 0
        allocate (hall(nx, vnax, nc), hs(nx, vnax), g(nc), ps(mfile))
        allocate (qmx(mfile), qmn(mfile), is(kmax), is3(kmax), dd(vnax))
        do c = 1, nc
            call file_lines(cand(c), hall(1, 1, c))
        end do
        call getvtx('CHARGE', 'SENS', iocc=ic, scal=sens2, nbret=nbret)
        do kd = 1, 2
            if (kd .eq. 1 .and. sens2 .eq. 'INVERSE') cycle
            if (kd .eq. 2 .and. sens2 .eq. 'DIRECT') cycle
            dd(:) = vd(:)
            if (kd .eq. 2) dd(:) = -vd(:)
! --------- candidates of the references
            nrb = nx*vnax*3
            allocate (rb(2*nrb))
            nrb = 0
            do i = 1, nx
                do a = 1, vnax
                    call push(rb, nrb, gx(i)-dd(a))
                    if (ile(a) .gt. 0.d0) then
                        call push(rb, nrb, gx(i)-dd(a)-0.5d0*ile(a))
                        call push(rb, nrb, gx(i)-dd(a)+0.5d0*ile(a))
                    end if
                end do
            end do
            call sort_unique(nrb, rb)
            if (any(ile(:) .gt. 0.d0)) then
                nr = nrb
                do i = 2, nr
                    call push(rb, nrb, 0.5d0*(rb(i-1)+rb(i)))
                end do
                call sort_unique(nrb, rb)
            end if
            allocate (rc(nrb*(2*mfile-1)))
            nr = 0
            do k = -(mfile-1), mfile-1
                do i = 1, nrb
                    nr = nr+1
                    rc(nr) = rb(i)+dble(k)*pitch
                end do
            end do
            call sort_unique(nr, rc)
            allocate (tt(nc, nr))
            do i = 1, nr
                do c = 1, nc
                    tt(c, i) = veh_eval(nx, gx, hall(1, 1, c), vnax, dd, ile, rc(i))
                end do
            end do
! --------- maximum (sg = 1) and minimum (sg = -1)
            do is2 = 1, 2
                sg = 1.d0
                if (is2 .eq. 2) sg = -1.d0
                call front_extremes(nc, cand, wfile, kmax, coefs, nr, rc, tt, mfile, pitch, sg, &
                                    val, kq, is, ns, ps)
                if (lfoot .or. any(ile(:) .gt. 0.d0)) then
                    do it = 1, 20
                        if (kq .eq. 0) exit
! ------------- best chain for these files
                        hs(:, :) = 0.d0
                        do q = 1, kq
                            hs(:, :) = hs(:, :)+hall(:, :, is(q))
                        end do
                        call veh_file_extremes(nx, gx, hs, vnax, dd, ile, mfile, pitch, ex1, &
                                               ex2, nq1, qmx, nq2, qmn)
                        val2 = coefs(kq)*ex1
                        if (is2 .eq. 2) val2 = coefs(kq)*ex2
                        if (sg*val2 .le. sg*val*(1.d0+1.d-12)) exit
                        val = val2
                        ns = nq1
                        ps(:) = qmx(:)
                        if (is2 .eq. 2) then
                            ns = nq2
                            ps(:) = qmn(:)
                        end if
! ------------- best files for this chain
                        do c = 1, nc
                            g(c) = 0.d0
                            do q = 1, ns
                                g(c) = g(c)+veh_eval(nx, gx, hall(1, 1, c), vnax, dd, ile, ps(q))
                            end do
                        end do
                        call file_set_extremes(nc, cand, g, wfile, kmax, coefs, sg, val2, kq2, is3)
                        if (sg*val2 .le. sg*val*(1.d0+1.d-12)) exit
                        val = val2
                        kq = kq2
                        is(:) = is3(:)
                    end do
                end if
                if (kq .eq. 0) cycle
                if (is2 .eq. 1 .and. val .gt. emax) then
                    emax = val
                    lmax = .true.
                    rmax = ps(1)
                    smax = sensk(kd)
                    l2max = ns .ge. 2
                    r2max = 0.d0
                    if (ns .ge. 2) r2max = ps(2)
                    lordmx = .true.
                    ordmax = cand(is(1))
                    kmx = kq
                    kdb(1) = kd
                    nsb(1) = ns
                    psb(1:ns, 1) = ps(1:ns)
                    kqb(1) = kq
                    isb(1:kq, 1) = is(1:kq)
                else if (is2 .eq. 2 .and. val .lt. emin) then
                    emin = val
                    lmin = .true.
                    rmin = ps(1)
                    smin = sensk(kd)
                    l2min = ns .ge. 2
                    r2min = 0.d0
                    if (ns .ge. 2) r2min = ps(2)
                    lordmn = .true.
                    ordmin = cand(is(1))
                    kmn = kq
                    kdb(2) = kd
                    nsb(2) = ns
                    psb(1:ns, 2) = ps(1:ns)
                    kqb(2) = kq
                    isb(1:kq, 2) = is(1:kq)
                end if
            end do
            deallocate (rb, rc, tt)
        end do
        if (niv .ge. 2) then
            write (ifm, '(A,1X,A,1X,A,2(1X,A,I3,1X,A,ES14.6))') 'CALC_TRAFIC files abreast', &
                nomlig(1:16), nomcha(1:16), 'MAX', kmx, 'Y1', ordmax, 'MIN', kmn, 'Y1', ordmin
        end if
        if (ldetail) then
            call surf_detail_alloc()
            do q = 1, kqb(1)
                call place_file(fsmx, cand(isb(q, 1)), nsb(1), psb(1, 1), kdb(1), coefs(kqb(1)))
            end do
            do q = 1, kqb(2)
                call place_file(fsmn, cand(isb(q, 2)), nsb(2), psb(1, 2), kdb(2), coefs(kqb(2)))
            end do
        end if
        deallocate (hall, hs, g, ps, qmx, qmn, is, is3, dd, psb, isb)
    end subroutine surface_front
!
! ----------------------------------------------------------------------
! EN 1991-2 Load Model 1 on an influence surface (4.2.3, 4.3.2): the
! carriageway [cy0, cy1] is divided into n notional lanes of width wl
! (w < 5.4: one lane of 3 m; 5.4 <= w < 6: two lanes of w/2; otherwise
! floor(w/3) lanes of 3 m); the lanes of rank r = 1..min(n, 3) carry a tandem
! system (two axles alpha_Qr Q_rk 1.2 m apart, wheels 2 m apart, centred in
! the lane, left off where favourable) and every lane and the remaining area
! the UDL alpha_q q_k on their unfavourable parts. As the lanes of rank >= 2
! and the remaining area carry the same UDL (alpha_qi = alpha_qr), the total
! is alpha_qr q_rk times the favourable integral over the carriageway, plus,
! for each lane of rank r <= 3 centred at y_r, its tandem and the excess
! (alpha_q q_k - alpha_qr q_rk) of its UDL over its strip: the positions
! y_r of the three ranked lanes, non-overlapping, are searched exhaustively on
! the candidates (wheels or lane edges on a grid line, carriageway edges,
! vertices of the parabolas of the strip integral, shifted by multiples of
! wl).
!
    subroutine lm1_surface()
        integer(kind=8) :: nl, ml, r, kd, c, i, k, nbase, c1, c2, c3
        real(kind=8) :: wc, wl, aq(3), aq1, aqi, aqr, qr, dq(3), dyw, best, v
        real(kind=8) :: sa, sb, sm, a2, b1, u, hh, rm, ts1, ts2, sg
        real(kind=8), allocatable :: base(:), gmx(:, :), gmn(:, :), rts(:, :), pk(:, :)
        real(kind=8), allocatable :: tsv(:, :)
        integer(kind=8), allocatable :: kts(:, :)
        real(kind=8) :: tsd(2), tsp(2), tsil(2), pm1(1), pm2(1)
        integer(kind=8) :: n1, n2, cb(3)
        wc = cy1-cy0
        if (wc .lt. 5.4d0) then
            nl = 1
            wl = 3.d0
        else if (wc .lt. 6.d0) then
            nl = 2
            wl = 0.5d0*wc
        else
            nl = int(wc/3.d0)
            wl = 3.d0
        end if
        if (wl .gt. wc+1.d-9) wl = wc
        ml = min(nl, 3_8)
! ----- adjustment factors: national annex class, or ALPHA_TS / ALPHA_UDL for
!       every lane (1.0 by default)
        classe = 0
        call getvis('CHARGE', 'CLASSE_TRAFIC', iocc=ic, scal=classe, nbret=nbret)
        if (classe .gt. 0) then
            aq(1:3) = alphats(1:3, classe)
            aq1 = alphaudl(1, classe)
            aqi = alphaudl(2, classe)
        else
            alpts = 1.d0
            alpudl = 1.d0
            call getvr8('CHARGE', 'ALPHA_TS', iocc=ic, scal=alpts, nbret=nbret)
            call getvr8('CHARGE', 'ALPHA_UDL', iocc=ic, scal=alpudl, nbret=nbret)
            aq(1:3) = alpts
            aq1 = alpudl
            aqi = alpudl
        end if
        aqr = aqi
        qr = aqr*qik
        dq(1) = aq1*q1k-qr
        dq(2:3) = aqi*qik-qr
        call getvtx('CHARGE', 'EMPREINTE', iocc=ic, scal=empr, nbret=nbret)
        tsd(1:2) = (/0.d0, 1.2d0/)
        tsil(1:2) = 0.d0
        if (empr .eq. 'OUI') tsil(1:2) = 0.4d0
        ylo = cy0+0.5d0*wl
        yhi = cy1-0.5d0*wl
        if (yhi .lt. ylo) yhi = ylo
! ----- candidates
        allocate (base(3*(8*ny+2)+4))
        nbase = 0
        do j = 1, ny
            do iw = 1, 2
                dyw = (dble(iw)-1.5d0)*2.d0
                call push(base, nbase, gy(j)-dyw)
                if (empr .eq. 'OUI') then
                    call push(base, nbase, gy(j)-dyw-0.2d0)
                    call push(base, nbase, gy(j)-dyw+0.2d0)
                end if
            end do
            call push(base, nbase, gy(j)-0.5d0*wl)
            call push(base, nbase, gy(j)+0.5d0*wl)
        end do
        call push(base, nbase, ylo)
        call push(base, nbase, yhi)
        call sort_unique(nbase, base)
        nb = nbase
        do i = 2, nb
            hh = 0.5d0*(base(i)-base(i-1))
            rm = base(i-1)+hh
            do k = 1, 2
                sa = surf_sign_integral(nx, ny, gx, gy, eta, 3.d0-2.d0*k, gx(1), gx(nx), &
                                        base(i-1)-0.5d0*wl, base(i-1)+0.5d0*wl)
                sb = surf_sign_integral(nx, ny, gx, gy, eta, 3.d0-2.d0*k, gx(1), gx(nx), &
                                        base(i)-0.5d0*wl, base(i)+0.5d0*wl)
                sm = surf_sign_integral(nx, ny, gx, gy, eta, 3.d0-2.d0*k, gx(1), gx(nx), &
                                        rm-0.5d0*wl, rm+0.5d0*wl)
                a2 = 0.5d0*(sa+sb)-sm
                b1 = 0.5d0*(sb-sa)
                if (abs(a2) .gt. 0.d0) then
                    u = -b1/(2.d0*a2)
                    if (abs(u) .lt. 1.d0) call push(base, nbase, rm+u*hh)
                end if
            end do
        end do
        call sort_unique(nbase, base)
        allocate (cand(nbase*(2*ml-1)))
        nc = 0
        do k = -(ml-1), ml-1
            do i = 1, nbase
                yy = base(i)+dble(k)*wl
                if (yy .lt. ylo-1.d-12*max(1.d0, abs(ylo)) .or. &
                    yy .gt. yhi+1.d-12*max(1.d0, abs(yhi))) cycle
                nc = nc+1
                cand(nc) = min(max(yy, ylo), yhi)
            end do
        end do
        call sort_unique(nc, cand)
        deallocate (base)
! ----- lane values: tandem of each rank and UDL excess over the strip
        allocate (gmx(nc, 3), gmn(nc, 3), rts(nc, 2), h(nx, 2), col(ny), tsv(nc, 2), kts(nc, 2))
        do c = 1, nc
            do i = 1, nx
                col(1:ny) = eta(i, 1:ny)
                sw = 0.d0
                do iw = 1, 2
                    yy = cand(c)+(dble(iw)-1.5d0)*2.d0
                    if (empr .eq. 'OUI') then
                        sw = sw+pl_integ(ny, gy, col, yy-0.2d0, yy+0.2d0)/0.4d0
                    else
                        sw = sw+pl_eval(ny, gy, col, yy)
                    end if
                end do
                h(i, 1) = 0.5d0*sw
                h(i, 2) = 0.5d0*sw
            end do
            ts1 = 0.d0
            ts2 = 0.d0
            rts(c, 1:2) = 0.d0
            do kd = 1, 2
                tsp(:) = tsd(:)
                if (kd .eq. 2) tsp(:) = -tsd(:)
                call veh_file_extremes(nx, gx, h, 2_8, tsp, tsil, 1_8, 1.d0, e1, e2, n1, pm1, &
                                       n2, pm2)
                if (e1 .gt. ts1) then
                    ts1 = e1
                    rts(c, 1) = pm1(1)
                    kts(c, 1) = kd
                end if
                if (e2 .lt. ts2) then
                    ts2 = e2
                    rts(c, 2) = pm2(1)
                    kts(c, 2) = kd
                end if
            end do
            tsv(c, 1) = ts1
            tsv(c, 2) = ts2
            sa = surf_sign_integral(nx, ny, gx, gy, eta, 1.d0, gx(1), gx(nx), &
                                    cand(c)-0.5d0*wl, cand(c)+0.5d0*wl)
            sb = surf_sign_integral(nx, ny, gx, gy, eta, -1.d0, gx(1), gx(nx), &
                                    cand(c)-0.5d0*wl, cand(c)+0.5d0*wl)
            do r = 1, 3
                gmx(c, r) = dq(r)*sa
                gmn(c, r) = dq(r)*sb
                if (r .le. ml) then
                    gmx(c, r) = gmx(c, r)+aq(r)*qtsk(r)*ts1
                    gmn(c, r) = gmn(c, r)+aq(r)*qtsk(r)*ts2
                end if
            end do
        end do
! ----- ranked lanes, non-overlapping (exhaustive over the candidates)
        allocate (pk(nc, 3))
        do k = 1, 2
            if (k .eq. 1) then
                pk(:, :) = gmx(:, :)
            else
                pk(:, :) = -gmn(:, :)
            end if
            best = -1.d300
            cb(:) = 0
            do c1 = 1, nc
                if (ml .eq. 1) then
                    v = pk(c1, 1)
                    if (v .gt. best) then
                        best = v
                        cb(1) = c1
                    end if
                    cycle
                end if
                do c2 = 1, nc
                    if (abs(cand(c2)-cand(c1)) .lt. wl-1.d-9*max(1.d0, wl)) cycle
                    if (ml .eq. 2) then
                        v = pk(c1, 1)+pk(c2, 2)
                        if (v .gt. best) then
                            best = v
                            cb(1:2) = (/c1, c2/)
                        end if
                        cycle
                    end if
                    do c3 = 1, nc
                        if (abs(cand(c3)-cand(c1)) .lt. wl-1.d-9*max(1.d0, wl)) cycle
                        if (abs(cand(c3)-cand(c2)) .lt. wl-1.d-9*max(1.d0, wl)) cycle
                        v = pk(c1, 1)+pk(c2, 2)+pk(c3, 3)
                        if (v .gt. best) then
                            best = v
                            cb(1:3) = (/c1, c2, c3/)
                        end if
                    end do
                end do
            end do
            if (k .eq. 1) then
                emax = qr*apos+best
                lmax = rts(cb(1), 1) .ne. 0.d0 .or. gmx(cb(1), 1) .ne. 0.d0
                rmax = rts(cb(1), 1)
                smax = sensk(1)
                lordmx = emax .gt. 0.d0
                ordmax = cand(cb(1))
                kmx = 0
                if (lordmx) kmx = nl
            else
                emin = qr*aneg-best
                lmin = rts(cb(1), 2) .ne. 0.d0 .or. gmn(cb(1), 1) .ne. 0.d0
                rmin = rts(cb(1), 2)
                smin = sensk(1)
                lordmn = emin .lt. 0.d0
                ordmin = cand(cb(1))
                kmn = 0
                if (lordmn) kmn = nl
            end if
! --------- detail: UDL qr on the carriageway, the excess and the tandem of
!           each ranked lane
            if (ldetail) then
                call surf_detail_alloc()
                sg = 3.d0-2.d0*k
                if (k .eq. 1) then
                    call surf_sign_detail(nx, ny, gx, gy, eta, sg, gx(1), gx(nx), cy0, cy1, qr, &
                                          fsmx)
                else
                    call surf_sign_detail(nx, ny, gx, gy, eta, sg, gx(1), gx(nx), cy0, cy1, qr, &
                                          fsmn)
                end if
                do r = 1, ml
                    c = cb(r)
                    if (c .eq. 0) cycle
                    if (k .eq. 1) then
                        call surf_sign_detail(nx, ny, gx, gy, eta, sg, gx(1), gx(nx), &
                                              cand(c)-0.5d0*wl, cand(c)+0.5d0*wl, dq(r), fsmx)
                        if (tsv(c, 1) .gt. 0.d0) then
                            call place_tandem(fsmx, rts(c, 1), kts(c, 1), cand(c), tsil(1), &
                                              aq(r)*qtsk(r))
                        end if
                    else
                        call surf_sign_detail(nx, ny, gx, gy, eta, sg, gx(1), gx(nx), &
                                              cand(c)-0.5d0*wl, cand(c)+0.5d0*wl, dq(r), fsmn)
                        if (tsv(c, 2) .lt. 0.d0) then
                            call place_tandem(fsmn, rts(c, 2), kts(c, 2), cand(c), tsil(1), &
                                              aq(r)*qtsk(r))
                        end if
                    end if
                end do
            end if
        end do
        deallocate (cand, gmx, gmn, rts, h, col, pk, tsv, kts)
    end subroutine lm1_surface

! ----------------------------------------------------------------------
! EN 1991-2 railway load models on an influence line, times the load
! classification factor alpha (LM71, SW/0; 6.3.2(3)P).
!   SW/0: 133 kN/m on two 15 m lengths 5.3 m apart; SW/2: 150 kN/m on two
!   25 m lengths 7 m apart (6.3.3): fixed patterns sliding on the line.
!   LM71 (fig. 6.1, 6.8.1): four 250 kN axles 1.6 m apart, 80 kN/m on any
!   favourable parts of the line except the 6.4 m occupied by the axles,
!   relieving axles ignored. For the maximum this is, on the positive part
!   eta+ of the line,
!       80 int eta+ + max_r [ sum 250 eta+(r + d_i) - 80 int_{r-0.8}^{r+5.6} eta+ ],
!   a convoy of four axles and one negative segment, whose exact search
!   (convoy_extremes) applies; the minimum likewise on eta-.
!
    subroutine rail_line()
        real(kind=8) :: alpha, d4(4), p4(4), sw(2), lw(2), ww(2), a, e1, e2, r1, r2
        real(kind=8), allocatable :: xs(:), ys(:), cs(:)
        integer(kind=8) :: ns, isg
        character(len=8) :: s1, s2
        aster_logical :: l1, l2
        alpha = 1.d0
        if (modele .ne. 'SW2') then
            call getvr8('CHARGE', 'COEF_CLASSIFICATION', iocc=ic, scal=alpha, nbret=nbret)
            if (nbret .eq. 0) alpha = 1.d0
        end if
        if (modele .eq. 'SW0' .or. modele .eq. 'SW2') then
            if (modele .eq. 'SW0') then
                sw = (/0.d0, 20.3d0/)
                lw = 15.d0
                ww = alpha*133.d3
            else
                sw = (/0.d0, 32.d0/)
                lw = 25.d0
                ww = 150.d3
            end if
            call convoy_extremes(n, xil, yil, cum, 0_8, d4, p4, 2_8, sw, lw, ww, rmax, rmin, &
                                 emax, emin, lmax, lmin, sensk(1), smax, smin)
            if (ldetail .and. .not. l2d) then
                call detail_alloc()
                do i = 1, 2
                    if (lmax) call det_uniform(1_8, rmax+sw(i), rmax+sw(i)+lw(i), ww(i))
                    if (lmin) call det_uniform(2_8, rmin+sw(i), rmin+sw(i)+lw(i), ww(i))
                end do
            end if
            return
        end if
        d4 = (/0.d0, 1.6d0, 3.2d0, 4.8d0/)
        p4 = alpha*250.d3
        sw(1) = -0.8d0
        lw(1) = 6.4d0
        ww(1) = -alpha*80.d3
        allocate (xs(2*n), ys(2*n), cs(2*n))
        do isg = 1, 2
            call sign_part(n, xil, yil, 3-2*isg, ns, xs, ys)
            cs(1) = 0.d0
            do i = 2, ns
                cs(i) = cs(i-1)+0.5d0*(xs(i)-xs(i-1))*(ys(i)+ys(i-1))
            end do
            e1 = 0.d0
            e2 = 0.d0
            r1 = 0.d0
            r2 = 0.d0
            l1 = .false.
            l2 = .false.
            s1 = ' '
            s2 = ' '
            if (isg .eq. 1) then
                ww(1) = -alpha*80.d3
                call convoy_extremes(ns, xs, ys, cs, 4_8, d4, p4, 1_8, sw, lw, ww, r1, r2, &
                                     e1, e2, l1, l2, sensk(1), s1, s2)
                a = cs(ns)
                emax = e1+alpha*80.d3*a
                rmax = r1
                lmax = l1
                smax = s1
            else
                call convoy_extremes(ns, xs, ys, cs, 4_8, d4, p4, 1_8, sw, lw, ww, r1, r2, &
                                     e1, e2, l1, l2, sensk(1), s1, s2)
                a = cs(ns)
                emin = e2+alpha*80.d3*a
                rmin = r2
                lmin = l2
                smin = s2
            end if
! --------- detail: 80 alpha kN/m on the zones of the sign, less under the
!           axles (6.4 m), the axles on these zones only (EN 1991-2 6.8.1)
            if (ldetail .and. .not. l2d) then
                call detail_alloc()
                if (isg .eq. 1) then
                    call lm71_detail(1_8, ns, xs, ys, l1, r1, alpha)
                else
                    call lm71_detail(-1_8, ns, xs, ys, l2, r2, alpha)
                end if
            end if
        end do
        deallocate (xs, ys, cs)
    end subroutine rail_line
!
    subroutine rail_surface()
        real(kind=8) :: yv, gauge, sg, e1x, e2x, r1x, r2x
        real(kind=8), allocatable :: xsv(:), ysv(:), csv(:), cl(:), fxk(:, :, :), wy(:)
        integer(kind=8) :: nsv, ko, i2, komx, komn, j2
        character(len=8) :: s1x, s2x
        aster_logical :: l1x, l2x, lsv
        call getvr8('CHARGE', 'Y_VOIE', iocc=ic, scal=yv, nbret=nbret)
        if (nbret .eq. 0) call utmess('F', 'TRAFIC_18', sk=nomcha)
        gauge = 1.435d0
        call getvr8('CHARGE', 'ECARTEMENT_RAIL', iocc=ic, scal=gauge, nbret=nbret)
! ----- the line of the track: rails at yv -/+ gauge/2, 5/9 of the load on
!       one, 4/9 on the other (ratio 1.25, EN 1991-2 6.3.5), both sides tried
        nsv = n
        lsv = allocated(xil)
        if (lsv) then
            call move_alloc(xil, xsv)
            call move_alloc(yil, ysv)
            call move_alloc(cum, csv)
        end if
        n = nx
        allocate (xil(n), yil(n), cum(n), cl(ny), fxk(nx, 2, 2))
        xil(1:n) = gx(1:nx)
        fxk(:, :, :) = 0.d0
        komx = 1
        komn = 1
        e1x = 0.d0
        e2x = 0.d0
        r1x = 0.d0
        r2x = 0.d0
        s1x = ' '
        s2x = ' '
        l1x = .false.
        l2x = .false.
        do ko = 1, 2
            sg = dble(2*ko-3)
            do i2 = 1, nx
                cl(1:ny) = eta(i2, 1:ny)
                yil(i2) = (5.d0*pl_eval(ny, gy, cl, yv+sg*0.5d0*gauge)+ &
                           4.d0*pl_eval(ny, gy, cl, yv-sg*0.5d0*gauge))/9.d0
            end do
            cum(1) = 0.d0
            do i2 = 2, n
                cum(i2) = cum(i2-1)+0.5d0*(xil(i2)-xil(i2-1))*(yil(i2)+yil(i2-1))
            end do
! --------- the line detail of this side (rail_line on the track line)
            if (ldetail) then
                l2d = .false.
                call rail_line()
                l2d = .true.
                fxk(:, 1, ko) = fdmx(:)
                fxk(:, 2, ko) = fdmn(:)
                deallocate (fdmx, fdmn)
            else
                call rail_line()
            end if
            if (ko .eq. 2 .and. emax .gt. e1x) komx = 2
            if (ko .eq. 2 .and. emin .lt. e2x) komn = 2
            if (ko .eq. 1 .or. emax .le. e1x) then
                if (ko .eq. 2) then
                    emax = e1x
                    rmax = r1x
                    smax = s1x
                    lmax = l1x
                end if
                e1x = emax
                r1x = rmax
                s1x = smax
                l1x = lmax
            end if
            if (ko .eq. 1 .or. emin .ge. e2x) then
                if (ko .eq. 2) then
                    emin = e2x
                    rmin = r2x
                    smin = s2x
                    lmin = l2x
                end if
                e2x = emin
                r2x = rmin
                s2x = smin
                l2x = lmin
            end if
        end do
! ----- detail: the line forces on the two rails of the governing side
        if (ldetail) then
            call surf_detail_alloc()
            allocate (wy(ny))
            do ko = 1, 2
                i2 = komx
                if (ko .eq. 2) i2 = komn
                sg = dble(2*i2-3)
                wy(:) = 0.d0
                call add_point(ny, gy, wy, yv+sg*0.5d0*gauge, 5.d0/9.d0)
                call add_point(ny, gy, wy, yv-sg*0.5d0*gauge, 4.d0/9.d0)
                do j2 = 1, ny
                    if (ko .eq. 1) then
                        fsmx(:, j2) = fsmx(:, j2)+fxk(:, 1, i2)*wy(j2)
                    else
                        fsmn(:, j2) = fsmn(:, j2)+fxk(:, 2, i2)*wy(j2)
                    end if
                end do
            end do
            deallocate (wy)
        end if
        deallocate (xil, yil, cum, cl, fxk)
        n = nsv
        if (lsv) then
            call move_alloc(xsv, xil)
            call move_alloc(ysv, yil)
            call move_alloc(csv, cum)
        end if
    end subroutine rail_surface
!
    subroutine lm71_detail(isg, ns, xs, ys, lpos, r, alpha)
        integer(kind=8), intent(in) :: isg, ns
        real(kind=8), intent(in) :: xs(ns), ys(ns), r, alpha
        aster_logical, intent(in) :: lpos
        integer(kind=8) :: k, isl
        real(kind=8) :: d4(4), u, v, xa
        d4 = (/0.d0, 1.6d0, 3.2d0, 4.8d0/)
        isl = (3-isg)/2
        do k = 1, ns-1
            if (isg*(ys(k)+ys(k+1)) .le. 0.d0) cycle
            call det_uniform(isl, xs(k), xs(k+1), alpha*80.d3)
            if (.not. lpos) cycle
            u = max(xs(k), r-0.8d0)
            v = min(xs(k+1), r+5.6d0)
            if (v .gt. u) call det_uniform(isl, u, v, -alpha*80.d3)
        end do
        if (.not. lpos) return
        do k = 1, 4
            xa = r+d4(k)
            if (isg*eta_at(ns, xs, ys, xa) .gt. 0.d0) call det_point(isl, xa, alpha*250.d3)
        end do
    end subroutine lm71_detail
!
! Part of one sign of a piecewise-linear line: y replaced by max(isgn y, 0)
! times isgn, the zero crossings inserted as vertices.
!
    subroutine sign_part(n, x, y, isgn, ns, xs, ys)
        integer(kind=8), intent(in) :: n, isgn
        real(kind=8), intent(in) :: x(n), y(n)
        integer(kind=8), intent(out) :: ns
        real(kind=8), intent(out) :: xs(2*n), ys(2*n)
        integer(kind=8) :: j
        real(kind=8) :: t
        ns = 0
        do j = 1, n
            if (j .gt. 1) then
                if (y(j-1)*y(j) .lt. 0.d0) then
                    t = y(j-1)/(y(j-1)-y(j))
                    ns = ns+1
                    xs(ns) = x(j-1)+t*(x(j)-x(j-1))
                    ys(ns) = 0.d0
                end if
            end if
            ns = ns+1
            xs(ns) = x(j)
            ys(ns) = isgn*max(isgn*y(j), 0.d0)
        end do
    end subroutine sign_part
!
! ----------------------------------------------------------------------
! Fascicule 61 A(l) on an influence surface. The carriageway [cy0, cy1] of
! width w holds n lanes (art. 2: one below 5 m, two from 5 to 6 m, else
! floor(w/3)) of width v = w/n. A set S of loaded lanes is loaded over the
! same longitudinal zones: the surface integrated across the lanes of S,
!     eta_S(x) = sum_{k in S} int_{lane k} eta(x, y) dy,
! is exactly piecewise linear on the grid abscissas (eta bilinear in the
! cells), and the density a1(|S|) a2 A(l), a2 = v0/v, with its floor, is
! placed on the worst zones of eta_S (al_extreme). Every set S is tried
! (at most two lanes in classes 2 and 3, or exactly NB_VOIE_CHARGEE lanes).
!
    subroutine al_surface()
        integer(kind=8) :: nl, k, i, m, ns, nreq, mbest(2), isg
        real(kind=8) :: wc, vl, e, lc, ebest(2), lbest(2)
        real(kind=8), allocatable :: elane(:, :), es(:), col(:), fx(:), wy(:)
        wc = cy1-cy0
        if (wc .lt. 5.d0) then
            nl = 1
        else if (wc .le. 6.d0) then
            nl = 2
        else
            nl = int(wc/3.d0+1.d-9)
        end if
        vl = wc/nl
        nreq = 0
        call getvis('CHARGE', 'NB_VOIE_CHARGEE', iocc=ic, scal=nreq, nbret=nbret)
        if (nbret .eq. 0) nreq = 0
        if (nreq .gt. nl) call utmess('F', 'TRAFIC_17', sk=nomcha, ni=2, vali=(/nreq, nl/))
        allocate (elane(nx, nl), es(nx), col(ny))
        do k = 1, nl
            do i = 1, nx
                col(:) = eta(i, :)
                elane(i, k) = pl_integ(ny, gy, col, cy0+(k-1)*vl, cy0+k*vl)
            end do
        end do
        ebest = 0.d0
        lbest = 0.d0
        mbest = 0
        do m = 1, 2_8**nl-1
            ns = popcnt(m)
            if (nreq .gt. 0 .and. ns .ne. nreq) cycle
            if (clpont .ge. 2 .and. ns .gt. 2) cycle
            es = 0.d0
            do k = 1, nl
                if (btest(m, k-1)) es = es+elane(:, k)
            end do
            do isg = 1, 2
                call al_extreme(nx, gx, es, 3-2*isg, fa1(min(ns, 5_8), clpont), &
                                fv0(clpont)/vl, e, lc)
                if (abs(e) .gt. abs(ebest(isg))) then
                    ebest(isg) = e
                    lbest(isg) = lc
                    mbest(isg) = m
                end if
            end do
        end do
        lal = .true.
        emax = ebest(1)
        emin = ebest(2)
        lchmax = lbest(1)
        lchmin = lbest(2)
! ----- number of loaded lanes, centre of the first one
        if (mbest(1) .ne. 0) then
            lordmx = .true.
            kmx = popcnt(mbest(1))
            ordmax = cy0+(trailz(mbest(1))+0.5d0)*vl
        end if
        if (mbest(2) .ne. 0) then
            lordmn = .true.
            kmn = popcnt(mbest(2))
            ordmin = cy0+(trailz(mbest(2))+0.5d0)*vl
        end if
! ----- detail: the density on the governing zones of eta_S, uniform across
!       each loaded lane
        if (ldetail) then
            call surf_detail_alloc()
            allocate (fx(nx), wy(ny))
            do isg = 1, 2
                m = mbest(isg)
                if (m .eq. 0) cycle
                ns = popcnt(m)
                es = 0.d0
                do k = 1, nl
                    if (btest(m, k-1)) es = es+elane(:, k)
                end do
                fx(:) = 0.d0
                call al_extreme(nx, gx, es, 3-2*isg, fa1(min(ns, 5_8), clpont), &
                                fv0(clpont)/vl, e, lc, fx)
                do k = 1, nl
                    if (.not. btest(m, k-1)) cycle
                    wy(:) = 0.d0
                    call add_uniform(ny, gy, wy, cy0+(k-1)*vl, cy0+k*vl, 1.d0)
                    do j = 1, ny
                        if (isg .eq. 1) then
                            fsmx(:, j) = fsmx(:, j)+fx(:)*wy(j)
                        else
                            fsmn(:, j) = fsmn(:, j)+fx(:)*wy(j)
                        end if
                    end do
                end do
            end do
            deallocate (fx, wy)
        end if
        deallocate (elane, es, col)
    end subroutine al_surface
!
    subroutine push(v, nv, x)
        real(kind=8), intent(inout) :: v(*)
        integer(kind=8), intent(inout) :: nv
        real(kind=8), intent(in) :: x
        nv = nv+1
        v(nv) = x
    end subroutine push
!
! ----------------------------------------------------------------------
! Ordinate of the influence line at x, zero outside [x(1), x(n)]; at a jump
! (abscissa given twice) the value after it, or before it with left
!
    function eta_at(n, x, y, xx, left) result(eta)
        integer(kind=8), intent(in) :: n
        real(kind=8), intent(in) :: x(n), y(n), xx
        logical, intent(in), optional :: left
        real(kind=8) :: eta
        integer(kind=8) :: lo, hi, mid
        if (present(left)) then
            if (left) then
                eta = pl_eval_left(n, x, y, xx)
                return
            end if
        end if
        eta = 0.d0
        if (xx .lt. x(1) .or. xx .gt. x(n)) return
        lo = 1
        hi = n
        do while (hi-lo .gt. 1)
            mid = (lo+hi)/2
            if (x(mid) .le. xx) then
                lo = mid
            else
                hi = mid
            end if
        end do
        if (x(hi) .eq. x(lo)) then
            eta = y(lo)
        else
            eta = y(lo)+(y(hi)-y(lo))*(xx-x(lo))/(x(hi)-x(lo))
        end if
    end function eta_at
!
! ----------------------------------------------------------------------
! Areas of the positive and negative parts of a piecewise linear line
!
    subroutine sign_areas(n, x, y, apos, aneg)
        integer(kind=8), intent(in) :: n
        real(kind=8), intent(in) :: x(n), y(n)
        real(kind=8), intent(out) :: apos, aneg
        integer(kind=8) :: i
        real(kind=8) :: h, ya, yb, t
        apos = 0.d0
        aneg = 0.d0
        do i = 1, n-1
            h = x(i+1)-x(i)
            ya = y(i)
            yb = y(i+1)
            if (ya .ge. 0.d0 .and. yb .ge. 0.d0) then
                apos = apos+0.5d0*h*(ya+yb)
            else if (ya .le. 0.d0 .and. yb .le. 0.d0) then
                aneg = aneg+0.5d0*h*(ya+yb)
            else
                t = ya/(ya-yb)
                if (ya .gt. 0.d0) then
                    apos = apos+0.5d0*t*h*ya
                    aneg = aneg+0.5d0*(1.d0-t)*h*yb
                else
                    aneg = aneg+0.5d0*t*h*ya
                    apos = apos+0.5d0*(1.d0-t)*h*yb
                end if
            end if
        end do
    end subroutine sign_areas
!
! ----------------------------------------------------------------------
! Integral of the line over [a, b] (zero outside its interval), exact for
! the piecewise linear line, through the prefix integrals cum
!
    function integ(n, x, y, cum, a, b) result(v)
        integer(kind=8), intent(in) :: n
        real(kind=8), intent(in) :: x(n), y(n), cum(n), a, b
        real(kind=8) :: v
        v = prefix(n, x, y, cum, b)-prefix(n, x, y, cum, a)
    end function integ
!
    function prefix(n, x, y, cum, xx) result(v)
        integer(kind=8), intent(in) :: n
        real(kind=8), intent(in) :: x(n), y(n), cum(n), xx
        real(kind=8) :: v
        integer(kind=8) :: lo, hi, mid
        if (xx .le. x(1)) then
            v = 0.d0
            return
        end if
        if (xx .ge. x(n)) then
            v = cum(n)
            return
        end if
        lo = 1
        hi = n
        do while (hi-lo .gt. 1)
            mid = (lo+hi)/2
            if (x(mid) .le. xx) then
                lo = mid
            else
                hi = mid
            end if
        end do
        v = cum(lo)+0.5d0*(xx-x(lo))*(y(lo)+eta_at(n, x, y, xx))
    end function prefix
!
! ----------------------------------------------------------------------
! Convoy turned around: axle offsets d -> -d, segment [s, s+L] -> [-s-L, -s]
!
    subroutine place_convoy(isl, r, sk)
        integer(kind=8), intent(in) :: isl
        real(kind=8), intent(in) :: r
        character(len=8), intent(in) :: sk
        integer(kind=8) :: k
        if (sk .eq. 'INVERSE') call mirror(nax, dax, nseg, sseg, lseg)
        do k = 1, nax
            call det_point(isl, r+dax(k), pax(k))
        end do
        do k = 1, nseg
            call det_uniform(isl, r+sseg(k), r+sseg(k)+lseg(k), wseg(k))
        end do
        if (sk .eq. 'INVERSE') call mirror(nax, dax, nseg, sseg, lseg)
    end subroutine place_convoy
!
! ----------------------------------------------------------------------
! Rows of the governing arrangements on a surface of CALC_SURF_INFL: the
! uniform load REPARTIE on the zones of each sign of the carriageway, then
! the forces on the grid nodes (rank in GROUP_NO, X, Y)
!
    subroutine put_detail_surface()
        integer(kind=8) :: k, i2, j2
        character(len=16) :: putd(7)
        character(len=24) :: vkd(3)
        real(kind=8) :: vrd(3)
        integer(kind=8) :: vid(1)
        if (.not. allocated(rkmap)) then
            call utmess('A', 'TRAFIC_20', sk=nomcha)
            if (allocated(fsmx)) deallocate (fsmx, fsmn)
            return
        end if
        call surf_detail_alloc()
        if (q .ne. 0.d0) then
            call surf_sign_detail(nx, ny, gx, gy, eta, 1.d0, gx(1), gx(nx), cy0, cy1, q, fsmx)
            call surf_sign_detail(nx, ny, gx, gy, eta, -1.d0, gx(1), gx(nx), cy0, cy1, q, fsmn)
        end if
        putd = (/nompar(1), nompar(2), nompd(1), nompd(2), nompd(3), nompd(4), nompd(5)/)
        vkd(1) = nomlig
        vkd(2) = nomcha
        do k = 1, 2
            vkd(3) = 'MAX'
            if (k .eq. 2) vkd(3) = 'MIN'
            do j2 = 1, ny
                do i2 = 1, nx
                    if (k .eq. 1) then
                        vrd(2) = coef*fsmx(i2, j2)
                    else
                        vrd(2) = coef*fsmn(i2, j2)
                    end if
                    if (vrd(2) .eq. 0.d0) cycle
                    vid(1) = rkmap(i2+nx*(j2-1))
                    vrd(1) = gx(i2)
                    vrd(3) = gy(j2)
                    call tbajli(resu, 7_8, putd, vid, vrd, vc, vkd, 0_8)
                end do
            end do
        end do
        deallocate (fsmx, fsmn)
    end subroutine put_detail_surface
!
! ----------------------------------------------------------------------
! Rows of the governing arrangements of the current line and load: the
! uniform load REPARTIE on the zones of each sign, then the nodal forces
!
    subroutine put_detail()
        integer(kind=8) :: k, isg, ns
        real(kind=8), allocatable :: xs(:), ys(:)
        character(len=16) :: putd(6)
        character(len=24) :: vkd(3)
        real(kind=8) :: vrd(2)
        integer(kind=8) :: vid(1)
        call detail_alloc()
        if (q .ne. 0.d0) then
            allocate (xs(2*n), ys(2*n))
            do isg = 1, -1, -2
                call sign_part(n, xil, yil, isg, ns, xs, ys)
                do k = 1, ns-1
                    if (isg*(ys(k)+ys(k+1)) .le. 0.d0) cycle
                    call det_uniform((3-isg)/2, xs(k), xs(k+1), q)
                end do
            end do
            deallocate (xs, ys)
        end if
        vkd(1) = nomlig
        vkd(2) = nomcha
        if (lreal) then
            call put_detail_real()
            deallocate (fdmx, fdmn)
            return
        end if
        putd = (/nompar(1), nompar(2), nompd(1), nompd(2), nompd(3), nompd(4)/)
        do isg = 1, 2
            vkd(3) = 'MAX'
            if (isg .eq. 2) vkd(3) = 'MIN'
            do k = 1, n
                if (isg .eq. 1) then
                    vrd(2) = coef*fdmx(k)
                else
                    vrd(2) = coef*fdmn(k)
                end if
                if (vrd(2) .eq. 0.d0) cycle
                vid(1) = k
                vrd(1) = xil(k)
                call tbajli(resu, 6_8, putd, vid, vrd, vc, vkd, 0_8)
            end do
        end do
        deallocate (fdmx, fdmn)
    end subroutine put_detail
!
! - rows of a table line: each force (ABSC, FORCE) and each uniform load
!   (ABSC, ABSC_FIN, FORCE_REPARTIE) at its real position, COEF included
    subroutine put_detail_real()
        integer(kind=8) :: k, isl
        character(len=16) :: putd(6)
        character(len=24) :: vkd(3)
        real(kind=8) :: vrd(3)
        integer(kind=8) :: vid(1)
        call tbajpa(resu, 2_8, nompr, typpr)
        vkd(1) = nomlig
        vkd(2) = nomcha
        vid(1) = 0
        do isl = 1, 2
            vkd(3) = 'MAX'
            if (isl .eq. 2) vkd(3) = 'MIN'
            do k = 1, nrec(isl)
                vrd(1) = reca(k, isl)
                if (reck(k, isl) .eq. 1) then
                    putd(1:5) = (/nompar(1), nompar(2), nompd(1), nompd(3), nompd(4)/)
                    vrd(2) = coef*recw(k, isl)
                    call tbajli(resu, 5_8, putd, vid, vrd, vc, vkd, 0_8)
                else
                    putd = (/nompar(1), nompar(2), nompd(1), nompd(3), nompr(1), nompr(2)/)
                    vrd(2) = recb(k, isl)
                    vrd(3) = coef*recw(k, isl)
                    call tbajli(resu, 6_8, putd, vid, vrd, vc, vkd, 0_8)
                end if
            end do
        end do
    end subroutine put_detail_real
!
! ----------------------------------------------------------------------
! Lever rule: point force p at abscissa x0 shared by the two nearest
! abscissae of the line (nothing outside the line)
!
    subroutine add_point(nn, x, f, x0, p)
        integer(kind=8), intent(in) :: nn
        real(kind=8), intent(in) :: x(nn), x0, p
        real(kind=8), intent(inout) :: f(nn)
        integer(kind=8) :: j
        real(kind=8) :: t
        if (x0 .lt. x(1) .or. x0 .gt. x(nn)) return
        do j = 1, nn-1
            if (x0 .le. x(j+1)) then
                t = (x0-x(j))/(x(j+1)-x(j))
                f(j) = f(j)+p*(1.d0-t)
                f(j+1) = f(j+1)+p*t
                return
            end if
        end do
    end subroutine add_point
!
! ----------------------------------------------------------------------
! Uniform load w on [a, b]: exact integrals of the hat functions of the
! abscissae of the line
!
    subroutine add_uniform(nn, x, f, a, b, w)
        integer(kind=8), intent(in) :: nn
        real(kind=8), intent(in) :: x(nn), a, b, w
        real(kind=8), intent(inout) :: f(nn)
        integer(kind=8) :: j
        real(kind=8) :: u, v, hh
        do j = 1, nn-1
            u = max(a, x(j))
            v = min(b, x(j+1))
            if (v .le. u) cycle
            hh = x(j+1)-x(j)
            f(j) = f(j)+w*((x(j+1)-u)**2-(x(j+1)-v)**2)/(2.d0*hh)
            f(j+1) = f(j+1)+w*((v-x(j))**2-(u-x(j))**2)/(2.d0*hh)
        end do
    end subroutine add_uniform
!
! ----------------------------------------------------------------------
    subroutine mirror(nax, d, nseg, s, l)
        integer(kind=8), intent(in) :: nax, nseg
        real(kind=8), intent(inout) :: d(*), s(*)
        real(kind=8), intent(in) :: l(*)
        integer(kind=8) :: k
        do k = 1, nax
            d(k) = -d(k)
        end do
        do k = 1, nseg
            s(k) = -s(k)-l(k)
        end do
    end subroutine mirror
!
! ----------------------------------------------------------------------
! Effect of the convoy at the reference position r
!
    function effect(n, x, y, cum, nax, d, p, nseg, s, l, w, r, left) result(e)
        integer(kind=8), intent(in) :: n, nax, nseg
        real(kind=8), intent(in) :: x(n), y(n), cum(n), d(*), p(*), s(*), l(*), w(*), r
        logical, intent(in), optional :: left
        real(kind=8) :: e
        integer(kind=8) :: k
        logical :: lleft
        lleft = .false.
        if (present(left)) lleft = left
        e = 0.d0
        do k = 1, nax
            e = e+p(k)*eta_at(n, x, y, r+d(k), lleft)
        end do
        do k = 1, nseg
            e = e+w(k)*integ(n, x, y, cum, r+s(k), r+s(k)+l(k))
        end do
    end function effect
!
! ----------------------------------------------------------------------
! Extremes of a convoy (axles and uniform segments). The effect is
! piecewise quadratic in the reference position r (linear without
! segments), with breakpoints where an axle or a segment end meets a vertex
! of the line. The extremes are therefore either at a breakpoint or at the
! vertex of the parabola of a piece, fitted exactly through its ends and
! midpoint: all are visited. Updates the running extremes (emax, emin) only
! when strictly exceeded (the empty deck, 0, is the initial value).
!
    subroutine convoy_extremes(n, x, y, cum, nax, d, p, nseg, s, l, w, rmax, rmin, &
                               emax, emin, lmax, lmin, sdir, smax, smin)
        integer(kind=8), intent(in) :: n, nax, nseg
        real(kind=8), intent(in) :: x(n), y(n), cum(n), d(*), p(*), s(*), l(*), w(*)
        real(kind=8), intent(inout) :: rmax, rmin, emax, emin
        aster_logical, intent(inout) :: lmax, lmin
        character(len=8), intent(in) :: sdir
        character(len=8), intent(inout) :: smax, smin
        integer(kind=8) :: j, k, nbr, ib
        real(kind=8) :: ea, em, eb, a2, b1, u, h, rm
        real(kind=8), allocatable :: br(:)
        nbr = n*(nax+2*nseg)
        allocate (br(nbr))
        nbr = 0
        do j = 1, n
            do k = 1, nax
                nbr = nbr+1
                br(nbr) = x(j)-d(k)
            end do
            do k = 1, nseg
                nbr = nbr+1
                br(nbr) = x(j)-s(k)
                nbr = nbr+1
                br(nbr) = x(j)-s(k)-l(k)
            end do
        end do
        call heapsort(nbr, br)
        ea = effect(n, x, y, cum, nax, d, p, nseg, s, l, w, br(1), .true.)
        call keep(ea, br(1), sdir, emax, emin, rmax, rmin, lmax, lmin, smax, smin)
        ea = effect(n, x, y, cum, nax, d, p, nseg, s, l, w, br(1))
        call keep(ea, br(1), sdir, emax, emin, rmax, rmin, lmax, lmin, smax, smin)
        do ib = 2, nbr
            if (br(ib) .le. br(ib-1)) cycle
! --------- the convoy just before a jump of the line (left limits)
            eb = effect(n, x, y, cum, nax, d, p, nseg, s, l, w, br(ib), .true.)
            call keep(eb, br(ib), sdir, emax, emin, rmax, rmin, lmax, lmin, smax, smin)
            eb = effect(n, x, y, cum, nax, d, p, nseg, s, l, w, br(ib))
            call keep(eb, br(ib), sdir, emax, emin, rmax, rmin, lmax, lmin, smax, smin)
            if (nseg .gt. 0) then
                h = 0.5d0*(br(ib)-br(ib-1))
                rm = br(ib-1)+h
                em = effect(n, x, y, cum, nax, d, p, nseg, s, l, w, rm)
                a2 = 0.5d0*(ea+eb)-em
                b1 = 0.5d0*(eb-ea)
                if (abs(a2) .gt. 0.d0) then
                    u = -b1/(2.d0*a2)
                    if (abs(u) .lt. 1.d0) then
                        eb = effect(n, x, y, cum, nax, d, p, nseg, s, l, w, rm+u*h)
                        call keep(eb, rm+u*h, sdir, emax, emin, rmax, rmin, lmax, lmin, &
                                  smax, smin)
                        eb = effect(n, x, y, cum, nax, d, p, nseg, s, l, w, br(ib))
                    end if
                end if
            end if
            ea = eb
        end do
        deallocate (br)
    end subroutine convoy_extremes
!
    subroutine keep(e, r, sdir, emax, emin, rmax, rmin, lmax, lmin, smax, smin)
        real(kind=8), intent(in) :: e, r
        character(len=8), intent(in) :: sdir
        real(kind=8), intent(inout) :: emax, emin, rmax, rmin
        aster_logical, intent(inout) :: lmax, lmin
        character(len=8), intent(inout) :: smax, smin
        if (e .gt. emax) then
            emax = e
            rmax = r
            smax = sdir
            lmax = .true.
        end if
        if (e .lt. emin) then
            emin = e
            rmin = r
            smin = sdir
            lmin = .true.
        end if
    end subroutine keep
!
! ----------------------------------------------------------------------
! Fascicule 61 A(l) on the zones of one sign (+1 / -1) of the line: the
! density max(a1 A(l), 4 - 0.002 l kN/m2) v0, A(l) = 0.23 + 36 / (l + 12)
! t/m2, depends on the loaded length l, so the worst case is the subset S of
! the zones maximising |v(l(S)) area(S)|. Exact enumeration of the subsets in
! Gray-code order (one zone enters or leaves per step).
!
    subroutine al_extreme(n, x, y, isgn, a1, v0, e, lch, f, isl)
        integer(kind=8), intent(in) :: n, isgn
        real(kind=8), intent(in) :: x(n), y(n), a1, v0
        real(kind=8), intent(out) :: e, lch
        real(kind=8), intent(inout), optional :: f(n)
        integer(kind=8), intent(in), optional :: isl
        integer(kind=8), parameter :: nzmax = 24
        real(kind=8) :: za(nzmax), zl(nzmax), zs(nzmax), ze(nzmax)
        real(kind=8) :: xa, xb, ya, yb, t, h, s, el, ar, ee
        real(kind=8) :: sa, sb
        integer(kind=8) :: i, nz, k, z, bit, mask, best
        aster_logical :: inzone
        nz = 0
        inzone = .false.
        do i = 1, n-1
            xa = x(i)
            xb = x(i+1)
            h = xb-xa
            if (h .le. 0.d0) cycle
            ya = isgn*y(i)
            yb = isgn*y(i+1)
! --------- part of [xa, xb] where the signed ordinate is > 0: [sa, sb]
            sa = xa
            sb = xb
            if (ya .le. 0.d0 .and. yb .le. 0.d0) then
                inzone = .false.
                cycle
            else if (ya .lt. 0.d0) then
                t = ya/(ya-yb)
                sa = xa+t*h
                ya = 0.d0
                inzone = .false.
            else if (yb .lt. 0.d0) then
                t = ya/(ya-yb)
                sb = xa+t*h
                yb = 0.d0
            end if
            if (.not. inzone) then
                nz = nz+1
                if (nz .gt. nzmax) call utmess('F', 'TRAFIC_5', si=nzmax)
                za(nz) = 0.d0
                zl(nz) = 0.d0
                zs(nz) = sa
            end if
            za(nz) = za(nz)+0.5d0*(sb-sa)*(ya+yb)
            zl(nz) = zl(nz)+(sb-sa)
            ze(nz) = sb
            inzone = (sb .eq. xb .and. yb .gt. 0.d0)
        end do
        e = 0.d0
        lch = 0.d0
        best = 0
        mask = 0
        el = 0.d0
        ar = 0.d0
        do k = 1, 2_8**nz-1
            z = trailz(k)
            bit = ishft(1_8, z)
            s = 1.d0
            if (iand(mask, bit) .ne. 0) s = -1.d0
            mask = ieor(mask, bit)
            el = el+s*zl(z+1)
            ar = ar+s*za(z+1)
            ee = al_density(max(el, 0.d0), a1, v0)*ar
            if (ee .gt. e) then
                e = ee
                best = mask
            end if
        end do
! ----- the winner summed again from its zones
        if (best .ne. 0) then
            el = 0.d0
            ar = 0.d0
            do z = 0, nz-1
                if (iand(best, ishft(1_8, z)) .ne. 0) then
                    el = el+zl(z+1)
                    ar = ar+za(z+1)
                end if
            end do
            lch = el
            e = al_density(el, a1, v0)*ar
! --------- detail: the density on the zones of the winner
            do z = 0, nz-1
                if (iand(best, ishft(1_8, z)) .eq. 0) cycle
                if (present(f)) call add_uniform(n, x, f, zs(z+1), ze(z+1), &
                                                 al_density(el, a1, v0))
! ------------- on the current line (same n and x): detail of the extremum isl
                if (present(isl)) call det_uniform(isl, zs(z+1), ze(z+1), al_density(el, a1, v0))
            end do
        end if
        e = isgn*e
    end subroutine al_extreme
!
    function al_density(l, a1, v0) result(v)
        real(kind=8), intent(in) :: l, a1, v0
        real(kind=8) :: v
        v = max(a1*(0.23d0+36.d0/(l+12.d0))*tf, (400.d0-0.2d0*l)*9.80665d0)*v0
    end function al_density
!
! ----------------------------------------------------------------------
! In-place ascending heap sort
!
    subroutine heapsort(nv, v)
        integer(kind=8), intent(in) :: nv
        real(kind=8), intent(inout) :: v(nv)
        integer(kind=8) :: i, last
        real(kind=8) :: t
        do i = nv/2, 1, -1
            call sift(v, i, nv)
        end do
        do last = nv, 2, -1
            t = v(1)
            v(1) = v(last)
            v(last) = t
            call sift(v, 1_8, last-1)
        end do
    end subroutine heapsort
!
    subroutine sift(v, start, last)
        real(kind=8), intent(inout) :: v(*)
        integer(kind=8), intent(in) :: start, last
        integer(kind=8) :: root, child
        real(kind=8) :: t
        root = start
        do while (2*root .le. last)
            child = 2*root
            if (child+1 .le. last) then
                if (v(child+1) .gt. v(child)) child = child+1
            end if
            if (v(root) .lt. v(child)) then
                t = v(root)
                v(root) = v(child)
                v(child) = t
                root = child
            else
                return
            end if
        end do
    end subroutine sift
!
end subroutine
