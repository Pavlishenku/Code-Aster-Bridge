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

subroutine op0043()
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_COMB_EUROCODE
!
!     Combinations of actions of EN 1990 (6.4.3.2 and 6.5.3):
!
!     ELU_FONDAMENTAL, expression 6.10:
!         sum gamma_G,j G_k,j + gamma_P P + gamma_Q,1 Q_k,1 + sum gamma_Q,i psi_0,i Q_k,i
!     or the pair 6.10a (every variable action at gamma_Q psi_0, none leading) and
!     6.10b (gamma_G,sup reduced by xi); ELS_CARACTERISTIQUE: G + P + Q_1 + sum psi_0,i Q_i;
!     ELS_FREQUENT: G + P + psi_1,1 Q_1 + sum psi_2,i Q_i; ELS_QUASI_PERMANENT:
!     G + P + sum psi_2,i Q_i.
!     ELU_EQU and ELU_GEO: expression 6.10 with the partial factors of the sets A
!     (EN 1990 A2, table A2.4(A): gamma_G,sup / gamma_G,inf = 1.05 / 0.95) and C
!     (table A2.4(C): 1.00 / 1.00, gamma_Q = 1.15 to 1.30), given per occurrence.
!     ELU_ACCIDENTEL, expression 6.11b: G + P + A_d + (psi_1,1 or psi_2,1) Q_1
!     + sum psi_2,i Q_i, one accidental action (occurrence of ACCIDENTELLE, its
!     cases together) at a time. ELU_SISMIQUE, expression 6.12b: G + P + A_Ed
!     + sum psi_2,i Q_i, psi_2 of the seismic situation (PSI2_SISMIQUE, EN 1998-2
!     4.1.2), one seismic action (occurrence of SISMIQUE) at a time.
!
!     Every variable action takes its turn as the leading action. Actions declared
!     incompatible (INCOMPATIBILITE) never meet in a combination: the accompanying
!     actions of a leading one are, in turn, each maximal set of mutually compatible
!     actions compatible with it (maximal cliques of the compatibility graph,
!     Bron-Kerbosch).
!
!     FORMAT INTERVALLE: each combination gives each case an interval of coefficients,
!     [gamma_inf, gamma_sup] for a permanent action, [0, gamma psi] for a variable one
!     (it acts only where unfavourable), [COEF_INF, COEF_SUP] for prestress at the SLS;
!     CALC_ENVELOPPE takes the most unfavourable value of each interval at each point.
!     FORMAT POST_COMBINAISON: explicit coefficients, every variable action of the
!     combination at its full value and the permanent actions (prestress) all at their
!     upper or all at their lower value.
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/titre.h"
#include "asterfort/utmess.h"
!
    integer(kind=8), parameter :: kperm = 1, kprec = 2, kvari = 3, kacci = 4, ksism = 5
! sets of partial factors: fundamental (B), EQU (A), GEO (C), accidental, seismic
    integer(kind=8), parameter :: sfond = 1, sequ = 2, sgeo = 3, sacc = 4, ssis = 5
    character(len=8) :: resu
    character(len=16) :: concep, nomcmd, expr, fmt, k16
    character(len=24) :: kname
    character(len=24), allocatable :: cname(:), aname(:), names(:), sits(:), lst(:)
    character(len=24), allocatable :: comb(:), csit(:), nompar(:), vk(:)
    character(len=8), allocatable :: typpar(:)
    integer(kind=8) :: nocc, iocc, n, nc, ncas, na, ii, jj, kk, nbret, nsit, isit, nk, ig, ip
    integer(kind=8) :: ia, ja
    integer(kind=8), allocatable :: ckind(:), cact(:)
    real(kind=8) :: xi, g1, g2, gx(4)
    integer(kind=8), allocatable :: accpsi(:)
    real(kind=8), allocatable :: cmin(:), cmax(:), c1(:, :), c2(:, :), psi(:, :), gam(:)
    real(kind=8), allocatable :: gsup(:), ginf(:), gelu(:), vr(:), r(:)
! per case: gamma_sup and gamma_inf of the sets A and C (permanent), nominal
! coefficient out of the ULS of the sets B, A, C (prestress: 0 for P0 of BPEL),
! index of the accidental or seismic action
    real(kind=8), allocatable :: gsa(:), gia(:), gsc(:), gic(:), pnom(:)
    real(kind=8), allocatable :: gama(:), gamc(:)
    integer(kind=8), allocatable :: cevt(:)
    integer(kind=8) :: nacc, nsis, ievt, kpsi
    character(len=8) :: kpsid
    logical, allocatable :: incomp(:, :)
    integer(kind=8), allocatable :: cliq(:)
    integer(kind=8) :: ncliq
    logical :: hasg, hasp
    integer(kind=8) :: vibid(1)
    complex(kind=8) :: cbid(1)
!
    call infmaj()
    call getres(resu, concep, nomcmd)
!
! - Cases and actions
!
    ncas = 0
    na = 0
    allocate (cname(0), ckind(0), cact(0), psi(4, 0), gsup(0), ginf(0), gelu(0))
    allocate (aname(0), gam(0), gama(0), gamc(0))
    allocate (gsa(0), gia(0), gsc(0), gic(0), pnom(0), cevt(0))
    gx = 0.d0
    call getfac('PERMANENTE', nocc)
    do iocc = 1, nocc
        call read_names('PERMANENTE', iocc, names)
        call getvr8('PERMANENTE', 'GAMMA_SUP', iocc=iocc, scal=g1, nbret=nbret)
        call getvr8('PERMANENTE', 'GAMMA_INF', iocc=iocc, scal=g2, nbret=nbret)
        call getvr8('PERMANENTE', 'GAMMA_SUP_EQU', iocc=iocc, scal=gx(1), nbret=nbret)
        call getvr8('PERMANENTE', 'GAMMA_INF_EQU', iocc=iocc, scal=gx(2), nbret=nbret)
        call getvr8('PERMANENTE', 'GAMMA_SUP_GEO', iocc=iocc, scal=gx(3), nbret=nbret)
        call getvr8('PERMANENTE', 'GAMMA_INF_GEO', iocc=iocc, scal=gx(4), nbret=nbret)
        do ii = 1, size(names)
            call add_case(names(ii), kperm, 0_8, [0.d0, 0.d0, 0.d0, 0.d0], g1, g2, 0.d0)
        end do
    end do
    call getfac('PRECONTRAINTE', nocc)
    do iocc = 1, nocc
        call read_names('PRECONTRAINTE', iocc, names)
        call getvr8('PRECONTRAINTE', 'GAMMA', iocc=iocc, scal=g1, nbret=nbret)
        k16 = ' '
        call getvtx('PRECONTRAINTE', 'FOURCHETTE', iocc=iocc, scal=k16, nbret=nbret)
        select case (k16)
        case ('EC2_POST_TENSION')
            g2 = 1.10d0
            xi = 0.90d0
        case ('EC2_PRETENSION')
            g2 = 1.05d0
            xi = 0.95d0
        case ('BPEL')
! cases (P0, Pm): P1 = 1.02 P0 - 0.80 (P0 - Pm), P2 = 0.98 P0 - 1.20 (P0 - Pm);
! Pm alone at the ULS
            if (size(names) .ne. 2) call utmess('F', 'COMBEUROCODE_8')
            call add_case(names(1), kprec, 0_8, [0.d0, 0.d0, 0.d0, 0.d0], 0.22d0, -0.22d0, 0.d0)
            pnom(ncas) = 0.d0
            call add_case(names(2), kprec, 0_8, [0.d0, 0.d0, 0.d0, 0.d0], 0.80d0, 1.20d0, g1)
            cycle
        case default
            call getvr8('PRECONTRAINTE', 'COEF_SUP', iocc=iocc, scal=g2, nbret=nbret)
            call getvr8('PRECONTRAINTE', 'COEF_INF', iocc=iocc, scal=xi, nbret=nbret)
        end select
        do ii = 1, size(names)
            call add_case(names(ii), kprec, 0_8, [0.d0, 0.d0, 0.d0, 0.d0], g2, xi, g1)
        end do
    end do
    call getfac('VARIABLE', nocc)
    do iocc = 1, nocc
        call getvtx('VARIABLE', 'NOM_ACTION', iocc=iocc, scal=kname, nbret=nbret)
        if (len_trim(kname) .gt. 10) call utmess('F', 'COMBEUROCODE_1', sk=kname)
        if (findloc(aname, kname, 1) .ne. 0) call utmess('F', 'COMBEUROCODE_2', sk=kname)
        aname = [aname, kname]
        na = na+1
        call getvr8('VARIABLE', 'GAMMA', iocc=iocc, scal=g1, nbret=nbret)
        gam = [gam, g1]
        call getvr8('VARIABLE', 'GAMMA_EQU', iocc=iocc, scal=g1, nbret=nbret)
        gama = [gama, g1]
        call getvr8('VARIABLE', 'GAMMA_GEO', iocc=iocc, scal=g1, nbret=nbret)
        gamc = [gamc, g1]
        call read_names('VARIABLE', iocc, names)
        nc = size(names)
        allocate (r(4*nc))
        call read_psi('PSI0', 0_8)
        call read_psi('PSI1', nc)
        call read_psi('PSI2', 2*nc)
        call getvr8('VARIABLE', 'PSI2_SISMIQUE', iocc=iocc, nbval=0, nbret=nbret)
        if (nbret .eq. 0) then
            r(3*nc+1:4*nc) = r(2*nc+1:3*nc)
        else
            call read_psi('PSI2_SISMIQUE', 3*nc)
        end if
        do ii = 1, nc
            call add_case(names(ii), kvari, na, [r(ii), r(nc+ii), r(2*nc+ii), r(3*nc+ii)], &
                          0.d0, 0.d0, 0.d0)
        end do
        deallocate (r)
    end do
!
! - Accidental and seismic actions: the cases of an occurrence act together
!
    call getfac('ACCIDENTELLE', nacc)
    allocate (accpsi(max(nacc, 1_8)))
    do iocc = 1, nacc
        call read_names('ACCIDENTELLE', iocc, names)
        call getvtx('ACCIDENTELLE', 'PSI_DOMINANTE', iocc=iocc, scal=kpsid, nbret=nbret)
        accpsi(iocc) = 2
        if (kpsid .eq. 'PSI2') accpsi(iocc) = 3
        do ii = 1, size(names)
            call add_case(names(ii), kacci, 0_8, [0.d0, 0.d0, 0.d0, 0.d0], 0.d0, 0.d0, 0.d0)
            cevt(ncas) = iocc
        end do
    end do
    call getfac('SISMIQUE', nsis)
    do iocc = 1, nsis
        call read_names('SISMIQUE', iocc, names)
        do ii = 1, size(names)
            call add_case(names(ii), ksism, 0_8, [0.d0, 0.d0, 0.d0, 0.d0], 0.d0, 0.d0, 0.d0)
            cevt(ncas) = iocc
        end do
    end do
    if (na .gt. 62) call utmess('F', 'COMBEUROCODE_5')
!
! - Incompatibilities
!
    allocate (incomp(na, na))
    incomp = .false.
    call getfac('INCOMPATIBILITE', nocc)
    do iocc = 1, nocc
        call getvtx('INCOMPATIBILITE', 'NOM_ACTION', iocc=iocc, nbval=0, nbret=n)
        n = -n
        if (allocated(lst)) deallocate (lst)
        allocate (lst(n))
        call getvtx('INCOMPATIBILITE', 'NOM_ACTION', iocc=iocc, nbval=n, vect=lst, nbret=n)
        do ii = 1, n
            ia = findloc(aname, lst(ii), 1)
            if (ia .eq. 0) call utmess('F', 'COMBEUROCODE_6', sk=lst(ii))
            do jj = 1, n
                ja = findloc(aname, lst(jj), 1)
                if (ja .ne. 0 .and. ja .ne. ia) incomp(ia, ja) = .true.
            end do
        end do
    end do
!
! - Combinations
!
    call getvtx(' ', 'EXPRESSION', scal=expr, nbret=nbret)
    xi = 1.d0
    if (expr .eq. '6.10a_b') call getvr8(' ', 'XI', scal=xi, nbret=nbret)
    call getvtx(' ', 'FORMAT', scal=fmt, nbret=nbret)
    call getvtx(' ', 'SITUATION', nbval=0, nbret=nsit)
    if (nsit .eq. 0) then
        nsit = 4
        allocate (sits(nsit))
        sits = [character(len=24) :: 'ELU_FONDAMENTAL', 'ELS_CARACTERISTIQUE', &
                'ELS_FREQUENT', 'ELS_QUASI_PERMANENT']
    else
        nsit = -nsit
        allocate (sits(nsit))
        call getvtx(' ', 'SITUATION', nbval=nsit, vect=sits, nbret=nbret)
    end if
!
    nk = 0
    allocate (comb(0), csit(0), c1(ncas, 0), c2(ncas, 0), cmin(ncas), cmax(ncas))
    do isit = 1, nsit
        select case (sits(isit))
        case ('ELU_FONDAMENTAL')
            if (expr .eq. '6.10') then
                call situation('ELU', sits(isit), 1.d0, 'GAMMA', 'PSI0', .true., sfond)
            else
                call situation('ELUA', sits(isit), 1.d0, 'NONE', 'PSI0', .false., sfond)
                call situation('ELUB', sits(isit), xi, 'GAMMA', 'PSI0', .true., sfond)
            end if
        case ('ELU_EQU')
            call situation('EQU', sits(isit), 1.d0, 'GAMMA', 'PSI0', .true., sequ)
        case ('ELU_GEO')
            call situation('GEO', sits(isit), 1.d0, 'GAMMA', 'PSI0', .true., sgeo)
        case ('ELU_ACCIDENTEL')
            if (nacc .eq. 0) call utmess('F', 'COMBEUROCODE_9', sk=sits(isit))
            do ievt = 1, nacc
                write (k16, '(A,I0)') 'ACC', ievt
                if (accpsi(ievt) .eq. 2) then
                    call situation(k16, sits(isit), 1.d0, 'PSI1', 'PSI2', .true., sacc)
                else
                    call situation(k16, sits(isit), 1.d0, 'NONE', 'PSI2', .false., sacc)
                end if
            end do
        case ('ELU_SISMIQUE')
            if (nsis .eq. 0) call utmess('F', 'COMBEUROCODE_9', sk=sits(isit))
            do ievt = 1, nsis
                write (k16, '(A,I0)') 'SIS', ievt
                call situation(k16, sits(isit), 1.d0, 'NONE', 'PSI2S', .false., ssis)
            end do
        case ('ELS_CARACTERISTIQUE')
            call situation('CAR', sits(isit), 1.d0, 'ONE', 'PSI0', .true., 0_8)
        case ('ELS_FREQUENT')
            call situation('FRE', sits(isit), 1.d0, 'PSI1', 'PSI2', .true., 0_8)
        case ('ELS_QUASI_PERMANENT')
            call situation('QP', sits(isit), 1.d0, 'NONE', 'PSI2', .false., 0_8)
        end select
    end do
!
! - Table
!
    call tbcrsd(resu, 'G')
    call titre()
    if (fmt .eq. 'INTERVALLE') then
        nompar = [character(len=24) :: 'NOM_COMB', 'SITUATION', 'NOM_CAS', 'COEF_MINI', &
                  'COEF_MAXI']
        typpar = [character(len=8) :: 'K24', 'K24', 'K24', 'R', 'R']
        call tbajpa(resu, 5_8, nompar, typpar)
! several prestress cases take their upper or lower values together (/P+, /P-)
        do kk = 1, nk
            hasp = count(ckind .eq. kprec .and. c1(:, kk) .ne. c2(:, kk)) .ge. 2
            do ip = 1, merge(2, 1, hasp)
                kname = comb(kk)
                if (hasp) kname = trim(kname)//merge('/P+', '/P-', ip .eq. 1)
                do ii = 1, ncas
                    if (ckind(ii) .ge. kvari .and. c1(ii, kk) .eq. 0.d0 .and. &
                        c2(ii, kk) .eq. 0.d0) cycle
                    g1 = c1(ii, kk)
                    g2 = c2(ii, kk)
                    if (hasp .and. ckind(ii) .eq. kprec) then
                        if (ip .eq. 1) g1 = g2
                        if (ip .eq. 2) g2 = g1
                    end if
                    call tbajli(resu, 5_8, nompar, vibid, [g1, g2], cbid, &
                                [kname, csit(kk), cname(ii)], 0_8)
                end do
            end do
        end do
    else
        nompar = [character(len=24) :: 'NOM_COMB', cname]
        allocate (typpar(ncas+1))
        typpar = 'R'
        typpar(1) = 'K24'
        call tbajpa(resu, ncas+1, nompar, typpar)
        allocate (vr(ncas), vk(1))
        do kk = 1, nk
            hasg = any(ckind .eq. kperm .and. c1(:, kk) .ne. c2(:, kk))
            hasp = any(ckind .eq. kprec .and. c1(:, kk) .ne. c2(:, kk))
            do ig = 1, merge(2, 1, hasg)
                do ip = 1, merge(2, 1, hasp)
                    kname = comb(kk)
                    if (hasg) kname = trim(kname)//merge('/G+', '/G-', ig .eq. 1)
                    if (hasp) kname = trim(kname)//merge('/P+', '/P-', ip .eq. 1)
                    do ii = 1, ncas
                        vr(ii) = c2(ii, kk)
                        if ((ckind(ii) .eq. kperm .and. ig .eq. 2) .or. &
                            (ckind(ii) .eq. kprec .and. ip .eq. 2)) vr(ii) = c1(ii, kk)
                    end do
                    vk(1) = kname
                    call tbajli(resu, ncas+1, nompar, vibid, vr, cbid, vk, 0_8)
                end do
            end do
        end do
    end if
!
contains
!
    subroutine read_names(fact, io, nm)
! NOM_CAS of an occurrence; a case name is used once.
        character(len=*), intent(in) :: fact
        integer(kind=8), intent(in) :: io
        character(len=24), allocatable, intent(inout) :: nm(:)
        integer(kind=8) :: nn, i
        call getvtx(fact, 'NOM_CAS', iocc=io, nbval=0, nbret=nn)
        nn = -nn
        if (allocated(nm)) deallocate (nm)
        allocate (nm(nn))
        call getvtx(fact, 'NOM_CAS', iocc=io, nbval=nn, vect=nm, nbret=nn)
        do i = 1, nn
            if (findloc(cname, nm(i), 1) .ne. 0) call utmess('F', 'COMBEUROCODE_3', sk=nm(i))
        end do
    end subroutine read_names
!
    subroutine read_psi(key, off)
! PSI0, PSI1, PSI2 or PSI2_SISMIQUE of a variable action: one value, or one per case.
        character(len=*), intent(in) :: key
        integer(kind=8), intent(in) :: off
        integer(kind=8) :: nn
        real(kind=8), allocatable :: v(:)
        call getvr8('VARIABLE', key, iocc=iocc, nbval=0, nbret=nn)
        nn = -nn
        allocate (v(nn))
        call getvr8('VARIABLE', key, iocc=iocc, nbval=nn, vect=v, nbret=nn)
        if (nn .eq. 1) then
            r(off+1:off+nc) = v(1)
        else if (nn .eq. nc) then
            r(off+1:off+nc) = v
        else
            k16 = key
            call utmess('F', 'COMBEUROCODE_4', sk=k16, si=nc)
        end if
        if (any(v .lt. 0.d0) .or. any(v .gt. 1.d0)) then
            k16 = key
            call utmess('F', 'COMBEUROCODE_7', sk=k16)
        end if
    end subroutine read_psi
!
    subroutine add_case(nm, kind, iact, ps, a1, a2, a3)
! Append a case: permanent (a1 = gamma_sup, a2 = gamma_inf), prestress (a1 = COEF_SUP,
! a2 = COEF_INF, a3 = GAMMA) or variable (psi of action iact).
        character(len=24), intent(in) :: nm
        integer(kind=8), intent(in) :: kind, iact
        real(kind=8), intent(in) :: ps(4), a1, a2, a3
        cname = [cname, nm]
        ckind = [ckind, kind]
        cact = [cact, iact]
        psi = reshape([psi, ps], [4_8, ncas+1])
        gsup = [gsup, a1]
        ginf = [ginf, a2]
        gelu = [gelu, a3]
        gsa = [gsa, gx(1)]
        gia = [gia, gx(2)]
        gsc = [gsc, gx(3)]
        gic = [gic, gx(4)]
        pnom = [pnom, 1.d0]
        cevt = [cevt, 0_8]
        ncas = ncas+1
    end subroutine add_case
!
    subroutine situation(pref, sit, xig, lead, acc, wlead, kset)
! Combinations of a situation: factor of the leading action (GAMMA, ONE, PSI1 or NONE)
! and of the accompanying ones (PSI0, PSI2 or PSI2S, times GAMMA at the ULS of the
! sets B, A and C); kset: set of partial factors (0 at the SLS).
        character(len=*), intent(in) :: pref, sit, lead, acc
        real(kind=8), intent(in) :: xig
        logical, intent(in) :: wlead
        integer(kind=8), intent(in) :: kset
        integer(kind=8) :: il, is, i, mask, cand
        mask = 0
        do i = 1, na
            mask = ibset(mask, i-1)
        end do
        if (.not. wlead .or. na .eq. 0) then
            call cliques(mask)
            do is = 1, ncliq
                call fill(0_8, cliq(is), lead, acc, kset, xig)
                call emit(label(pref, ' ', is, ncliq), sit)
            end do
        else
            do il = 1, na
                cand = ibclr(mask, il-1)
                do i = 1, na
                    if (incomp(il, i)) cand = ibclr(cand, i-1)
                end do
                call cliques(cand)
                do is = 1, ncliq
                    call fill(il, cliq(is), lead, acc, kset, xig)
                    call emit(label(pref, aname(il), is, ncliq), sit)
                end do
            end do
        end if
    end subroutine situation
!
    function label(pref, act, is, ns) result(nm)
! PREF[_ACTION][_k]
        character(len=*), intent(in) :: pref, act
        integer(kind=8), intent(in) :: is, ns
        character(len=24) :: nm
        character(len=8) :: kn
        nm = pref
        if (act .ne. ' ') nm = trim(nm)//'_'//trim(act)
        if (ns .gt. 1) then
            write (kn, '(I0)') is
            nm = trim(nm)//'_'//trim(kn)
        end if
    end function label
!
    subroutine fill(il, set, lead, acc, kset, xig)
! Intervals of the cases for the leading action il (0: none) and the accompanying set;
! the accidental or seismic action ievt of the situation acts with its cases at 1.
        integer(kind=8), intent(in) :: il, set, kset
        character(len=*), intent(in) :: lead, acc
        real(kind=8), intent(in) :: xig
        integer(kind=8) :: i, a
        real(kind=8) :: f
        logical :: uls, gamq
        uls = kset .ne. 0
        gamq = kset .eq. sfond .or. kset .eq. sequ .or. kset .eq. sgeo
        do i = 1, ncas
            select case (ckind(i))
            case (kperm)
                select case (kset)
                case (sfond)
                    cmin(i) = ginf(i)
                    cmax(i) = xig*gsup(i)
                case (sequ)
                    cmin(i) = gia(i)
                    cmax(i) = gsa(i)
                case (sgeo)
                    cmin(i) = gic(i)
                    cmax(i) = gsc(i)
                case default
                    cmin(i) = 1.d0
                    cmax(i) = 1.d0
                end select
            case (kprec)
                if (gamq) then
                    cmin(i) = gelu(i)
                    cmax(i) = gelu(i)
                else if (uls) then
                    cmin(i) = pnom(i)
                    cmax(i) = pnom(i)
                else
                    cmin(i) = ginf(i)
                    cmax(i) = gsup(i)
                end if
            case (kacci, ksism)
                f = 0.d0
                if ((kset .eq. sacc .and. ckind(i) .eq. kacci) .or. &
                    (kset .eq. ssis .and. ckind(i) .eq. ksism)) then
                    if (cevt(i) .eq. ievt) f = 1.d0
                end if
                cmin(i) = f
                cmax(i) = f
            case default
                a = cact(i)
                f = 0.d0
                if (a .eq. il) then
                    select case (lead)
                    case ('GAMMA')
                        f = gam(a)
                    case ('ONE')
                        f = 1.d0
                    case ('PSI1')
                        f = psi(2, i)
                    end select
                    if (lead .eq. 'GAMMA' .and. kset .eq. sequ) f = gama(a)
                    if (lead .eq. 'GAMMA' .and. kset .eq. sgeo) f = gamc(a)
                else if (btest(set, a-1)) then
                    select case (acc)
                    case ('PSI0')
                        kpsi = 1
                    case ('PSI2')
                        kpsi = 3
                    case default
                        kpsi = 4
                    end select
                    f = psi(kpsi, i)
                    select case (kset)
                    case (sfond)
                        f = f*gam(a)
                    case (sequ)
                        f = f*gama(a)
                    case (sgeo)
                        f = f*gamc(a)
                    end select
                end if
                cmin(i) = min(0.d0, f)
                cmax(i) = max(0.d0, f)
            end select
        end do
    end subroutine fill
!
    subroutine emit(nm, sit)
! Append a combination, unless the situation already has the same one.
        character(len=24), intent(in) :: nm
        character(len=*), intent(in) :: sit
        integer(kind=8) :: k
        character(len=24) :: ks
        ks = sit
        do k = 1, nk
            if (csit(k) .eq. ks .and. all(c1(:, k) .eq. cmin) .and. all(c2(:, k) .eq. cmax)) &
                return
        end do
        comb = [comb, nm]
        csit = [csit, ks]
        c1 = reshape([c1, cmin], [ncas, nk+1])
        c2 = reshape([c2, cmax], [ncas, nk+1])
        nk = nk+1
    end subroutine emit
!
    subroutine cliques(cand)
! Maximal sets of mutually compatible actions among cand (Bron-Kerbosch).
        integer(kind=8), intent(in) :: cand
        ncliq = 0
        if (allocated(cliq)) deallocate (cliq)
        allocate (cliq(0))
        call bk(0_8, cand, 0_8)
    end subroutine cliques
!
    recursive subroutine bk(rr, pp, xx)
        integer(kind=8), intent(in) :: rr, pp, xx
        integer(kind=8) :: p, x, v, nb, j
        if (pp .eq. 0 .and. xx .eq. 0) then
            cliq = [cliq, rr]
            ncliq = ncliq+1
            return
        end if
        p = pp
        x = xx
        do v = 1, na
            if (.not. btest(p, v-1)) cycle
            nb = 0
            do j = 1, na
                if (j .ne. v .and. .not. incomp(v, j)) nb = ibset(nb, j-1)
            end do
            call bk(ibset(rr, v-1), iand(p, nb), iand(x, nb))
            p = ibclr(p, v-1)
            x = ibset(x, v-1)
        end do
    end subroutine bk
!
end subroutine op0043
