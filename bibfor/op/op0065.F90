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

subroutine op0065()
    use wind_module, only: wnd_terrain, wnd_region, wnd_cprob, wnd_ki, wnd_profile
    use vortex_module, only: vtx_st_rect, vtx_clat0_circle, vtx_clat, vtx_lcorr, vtx_abs_int, &
                             vtx_sq_int, vtx_regions, vtx_window, vtx_ncycles, vtx_ag_rect
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_TOURBILLON
!
!     Vortex shedding of EN 1991-1-4, annex E, approach 1 (see vortex_module)
!     for the modes of MODE_MECA. The excited element is the chain of segment
!     cells of GROUP_MA; the cross-wind mode shape is the component NOM_CMP,
!     normalised to 1 at its largest value on the chain. For each mode:
!       vcrit = b n / St (E.2), Sc = 2 delta m_e / (rho b^2) (E.4),
!       K = int |phi| / (4 pi int phi^2) (E.9) over the chain,
!       Kw = sum int_Lj |phi| / int |phi| <= 0.6 (E.8), the windows Lj
!       centred at the antinodes (the largest one, or all of them) and kept in
!       their half-wave, their length from table E.4 at y_F(s_j),
!       y_F,max / b = K Kw c_lat / (St^2 Sc) (E.7), fixed point from L = 6 b,
!       c_lat from table E.3 with vm at the centre of the window (largest
!       over the windows),
!       F_w = m_e (2 pi n)^2 y_F,max at the antinode (E.6),
!       N from (E.10) with v0 = 0.2 vm, at least NB_CYCLES_MIN.
!     The equivalent mass m_e is MASSE_LINEIQUE or, by default, the
!     generalised mass of the normalised mode over int phi^2 on the chain
!     (F.4 with the mass of the whole mode). When vcrit > 1.25 vm (E.1) the
!     row says ETUDE = 'NON' and carries no amplitude. COEF_MODE = y_F,max /
!     max|phi| scales the mode of MODE_MECA into the vortex response.
!     Galloping (E.2): onset velocity vCG = 2 Sc n b / aG (E.18), aG given
!     (A_G), from table E.7 for a rectangle with 1/3 <= d/b <= 2, else 10;
!     GALOP = 'OUI' when vCG <= 1.25 vm (E.19 not met), INTERACTION = 'OUI'
!     when 0.7 < vCG / vcrit < 1.5 (E.20).
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getres.h"
#include "asterfort/cnocns.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/getelem.h"
#include "asterfort/getvid.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/jedetr.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnum.h"
#include "asterfort/rsadpa.h"
#include "asterfort/rsexch.h"
#include "asterfort/rsorac.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/titre.h"
#include "asterfort/utmess.h"
!
    real(kind=8), parameter :: pi = 3.141592653589793238d0
    character(len=8) :: resu, mode, mesh, k8b, cmp
    character(len=16) :: concep, nomcmd, annex, cat, region, k16
    character(len=19) :: cham, cns
    character(len=24), parameter :: lcell = '&&OP0065.CELLS'
    character(len=24) :: nompar(23)
    character(len=8) :: typpar(23), etude, galop, inter
    integer(kind=8) :: nbret, nbord, nm, im, iord, ncell, ic, k, j, n, nn, ncmp, icm, ijv
    integer(kind=8) :: nreg, it, jmax, nsel, kcur, kprev, nd
    integer(kind=8) :: tord(1)
    integer(kind=8), allocatable :: ordr(:), chain(:), deg(:), first(:), other(:), ia(:)
    integer(kind=8), allocatable :: sel(:), nodes2(:, :)
    integer(kind=8), pointer :: cells(:) => null(), cnx(:) => null(), cnsd(:) => null()
    real(kind=8), pointer :: coor(:) => null(), cnsv(:) => null()
    character(len=8), pointer :: cnsc(:) => null()
    aster_logical, pointer :: cnsl(:) => null()
    logical :: ok, site, rect, circle, allant, conv
    real(kind=8) :: b, d, st, c0, c0u, nu, rho, mlin, vmc, vb0, vb, cdir, cseas, cprob, t, z0
    real(kind=8) :: zmin, co, ki, cr, vm, iv, qp, rbid, mg, pmax, sq, den, kk, freq, vcrit
    real(kind=8) :: delta, me, sc, yb, ynew, num, lb, a1, b1, clat, cj, vmj, kw, re
    real(kind=8) :: vma, fw, ncyc, tlife, eps0, nmin, used, ag, vcg
    real(kind=8), allocatable :: amor(:), s(:), p(:), zh(:), r1(:), r2(:)
    complex(kind=8) :: cbid(1)
!
    call infmaj()
    call getres(resu, concep, nomcmd)
    rbid = 0.d0
    cbid(1) = dcmplx(0.d0, 0.d0)
    k8b = ' '
!
! - Cross-section, air, options
!
    call getvr8(' ', 'LARGEUR', scal=b, nbret=nbret)
    call getvtx(' ', 'FORME', scal=k16, nbret=nbret)
    rect = nbret .ne. 0 .and. k16 .eq. 'RECTANGLE'
    circle = nbret .ne. 0 .and. k16 .eq. 'CERCLE'
    c0u = -1.d0
    call getvr8(' ', 'C_LAT0', scal=c0u, nbret=nbret)
    st = 0.d0
    call getvr8(' ', 'STROUHAL', scal=st, nbret=nbret)
    if (rect) then
        call getvr8(' ', 'PROFONDEUR', scal=d, nbret=nbret)
        st = vtx_st_rect(d/b, ok)
        if (.not. ok) call utmess('F', 'TOURBILLON_3', sr=d/b)
    else if (circle) then
        st = 0.18d0
    end if
    ag = 10.d0
    if (rect) then
        ag = vtx_ag_rect(d/b, ok)
        if (.not. ok) ag = 10.d0
    end if
    call getvr8(' ', 'A_G', scal=ag, nbret=nbret)
    call getvr8(' ', 'VISCOSITE', scal=nu, nbret=nbret)
    call getvr8(' ', 'RHO', scal=rho, nbret=nbret)
    mlin = -1.d0
    call getvr8(' ', 'MASSE_LINEIQUE', scal=mlin, nbret=nbret)
    call getvtx(' ', 'NOM_CMP', scal=cmp, nbret=nbret)
    call getvtx(' ', 'CORRELATION', scal=k16, nbret=nbret)
    allant = k16 .eq. 'TOUS_VENTRES'
    call getvr8(' ', 'DUREE_VIE', scal=tlife, nbret=nbret)
    tlife = 3.2d7*tlife
    call getvr8(' ', 'EPS_0', scal=eps0, nbret=nbret)
    call getvr8(' ', 'NB_CYCLES_MIN', scal=nmin, nbret=nbret)
!
! - Mean wind: constant, or profile of the site (as CALC_VENT)
!
    call getvr8(' ', 'VITESSE_MOY', scal=vmc, nbret=nbret)
    site = nbret .eq. 0
    if (site) then
        call getvtx(' ', 'ANNEXE', scal=annex, nbret=nbret)
        call getvr8(' ', 'VB_0', scal=vb0, nbret=nbret)
        if (nbret .eq. 0) then
            call getvtx(' ', 'REGION', scal=region, nbret=nbret)
            if (annex .ne. 'FR') call utmess('F', 'VENT_1', sk=region)
            call wnd_region(region, vb0, ok)
        end if
        call getvr8(' ', 'C_DIR', scal=cdir, nbret=nbret)
        call getvr8(' ', 'C_SEASON', scal=cseas, nbret=nbret)
        cprob = 1.d0
        call getvr8(' ', 'C_PROB', scal=cprob, nbret=nbret)
        call getvr8(' ', 'PERIODE_RETOUR', scal=t, nbret=nbret)
        if (nbret .ne. 0) then
            if (t .le. 1.d0) call utmess('F', 'VENT_2', sr=t)
            cprob = wnd_cprob(annex, t)
        end if
        vb = cdir*cseas*cprob*vb0
        call getvtx(' ', 'CATEGORIE_TERRAIN', scal=cat, nbret=nbret)
        if (nbret .ne. 0) then
            call wnd_terrain(annex, cat, z0, zmin, ok)
            if (.not. ok) call utmess('F', 'VENT_3', nk=2, valk=[cat, annex])
        else
            call getvr8(' ', 'Z0', scal=z0, nbret=nbret)
            if (nbret .eq. 0) call utmess('F', 'TOURBILLON_4')
            call getvr8(' ', 'Z_MIN', scal=zmin, nbret=nbret)
        end if
        call getvr8(' ', 'C_O', scal=co, nbret=nbret)
        ki = wnd_ki(annex, z0)
    end if
!
! - Modes and damping
!
    call getvid(' ', 'MODE_MECA', scal=mode, nbret=nbret)
    call rsorac(mode, 'LONUTI', 0_8, rbid, k8b, cbid(1), rbid, k8b, tord, 1_8, nbret)
    nbord = tord(1)
    allocate (ordr(max(nbord, 1)))
    call rsorac(mode, 'TOUT_ORDRE', 0_8, rbid, k8b, cbid(1), rbid, k8b, ordr, nbord, nbret)
    call getvis(' ', 'NUME_ORDRE', nbval=0, nbret=nm)
    if (nm .ne. 0) then
        nm = -nm
        deallocate (ordr)
        allocate (ordr(nm))
        call getvis(' ', 'NUME_ORDRE', nbval=nm, vect=ordr, nbret=nbret)
    else
        nm = nbord
    end if
    if (nm .eq. 0) call utmess('F', 'RAFALE_2', sk=mode)
    k16 = 'AMOR_REDUIT'
    call getvr8(' ', k16, nbval=0, nbret=nn)
    if (nn .eq. 0) k16 = 'DECR_LOG'
    call getvr8(' ', k16, nbval=0, nbret=nn)
    nn = -nn
    allocate (amor(nn))
    call getvr8(' ', k16, nbval=nn, vect=amor, nbret=nbret)
    if (nn .ne. 1 .and. nn .ne. nm) call utmess('F', 'RAFALE_3', ni=2, vali=[nn, nm])
    if (k16 .eq. 'AMOR_REDUIT') amor = 2.d0*pi*amor
!
! - Chain of the segments of GROUP_MA: nodes chain(1:n), abscissae s, heights zh
!
    call rsexch('F', mode, 'DEPL', ordr(1), cham, nbret)
    call dismoi('NOM_MAILLA', cham, 'CHAMP', repk=mesh)
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
    call getelem(mesh, ' ', 1_8, 'F', lcell, ncell)
    call jeveuo(lcell, 'L', vi=cells)
    call dismoi('NB_NO_MAILLA', mesh, 'MAILLAGE', repi=nd)
    allocate (nodes2(2, ncell), deg(nd), first(nd), other(nd))
    deg = 0
    first = 0
    other = 0
    do ic = 1, ncell
        call jeveuo(jexnum(mesh//'.CONNEX', cells(ic)), 'L', vi=cnx)
        if (size(cnx) .lt. 2) call utmess('F', 'TOURBILLON_1', sk=mesh)
        nodes2(:, ic) = cnx(1:2)
        do k = 1, 2
            deg(cnx(k)) = deg(cnx(k))+1
            if (first(cnx(k)) .eq. 0) then
                first(cnx(k)) = ic
            else
                other(cnx(k)) = ic
            end if
        end do
    end do
    if (any(deg .gt. 2) .or. count(deg .eq. 1) .ne. 2) call utmess('F', 'TOURBILLON_1', sk=mesh)
    n = ncell+1
    allocate (chain(n), s(n), zh(n), p(n), r1(n), r2(n), ia(n), sel(n))
    chain(1) = findloc(deg, 1_8, 1)
    ic = first(chain(1))
    do k = 2, n
        kprev = chain(k-1)
        if (nodes2(1, ic) .eq. kprev) then
            chain(k) = nodes2(2, ic)
        else
            chain(k) = nodes2(1, ic)
        end if
        kcur = chain(k)
        if (k .lt. n) then
            if (first(kcur) .eq. ic) then
                ic = other(kcur)
            else
                ic = first(kcur)
            end if
            if (ic .eq. 0) call utmess('F', 'TOURBILLON_1', sk=mesh)
        end if
    end do
    s(1) = 0.d0
    do k = 1, n
        if (k .gt. 1) s(k) = s(k-1)+norm2(coor(3*chain(k)-2:3*chain(k))- &
                                          coor(3*chain(k-1)-2:3*chain(k-1)))
        zh(k) = coor(3*chain(k))
    end do
!
! - Table
!
    call tbcrsd(resu, 'G')
    call titre()
    nompar = [character(len=24) :: 'NUME_ORDRE', 'NB_VENTRES', 'ETUDE', 'FREQ', 'V_CRIT', &
              'V_M', 'ST', 'SC', 'M_E', 'C_LAT', 'K', 'K_W', 'L_CORR', 'ABSC_VENTRE', &
              'Y_F_MAX', 'F_W', 'COEF_MODE', 'NB_CYCLES', 'C_LAT0', 'A_G', 'V_CG', 'GALOP', &
              'INTERACTION']
    typpar = [character(len=8) :: 'I', 'I', 'K8', 'R', 'R', 'R', 'R', 'R', 'R', 'R', 'R', &
              'R', 'R', 'R', 'R', 'R', 'R', 'R', 'R', 'R', 'R', 'K8', 'K8']
    call tbajpa(resu, 23_8, nompar, typpar)
!
    cns = '&&OP0065.CNS'
    do im = 1, nm
        iord = ordr(im)
        call rsadpa(mode, 'L', 1_8, 'FREQ', iord, 0_8, sjv=ijv)
        freq = zr(ijv)
        call rsadpa(mode, 'L', 1_8, 'MASS_GENE', iord, 0_8, sjv=ijv)
        mg = zr(ijv)
        if (freq .le. 0.d0 .or. mg .le. 0.d0) call utmess('F', 'RAFALE_4', si=iord)
        delta = amor(min(im, size(amor)))
        call rsexch('F', mode, 'DEPL', iord, cham, nbret)
        call cnocns(cham, 'V', cns)
        call jeveuo(cns//'.CNSD', 'L', vi=cnsd)
        call jeveuo(cns//'.CNSC', 'L', vk8=cnsc)
        call jeveuo(cns//'.CNSV', 'L', vr=cnsv)
        call jeveuo(cns//'.CNSL', 'L', vl=cnsl)
        ncmp = cnsd(2)
        icm = findloc(cnsc(1:ncmp), cmp, 1)
        if (icm .eq. 0) call utmess('F', 'TOURBILLON_2', sk=cmp, si=iord)
        do k = 1, n
            j = (chain(k)-1)*ncmp+icm
            p(k) = 0.d0
            if (cnsl(j)) p(k) = cnsv(j)
        end do
        call detrsd('CHAM_NO_S', cns)
        pmax = maxval(abs(p))
        if (pmax .le. 0.d0) call utmess('F', 'TOURBILLON_2', sk=cmp, si=iord)
        p = p/pmax
!
!       mode shape factor, equivalent mass, Scruton number, critical velocity
        den = vtx_abs_int(s, p, s(1), s(n))
        sq = vtx_sq_int(s, p)
        kk = den/(4.d0*pi*sq)
        if (mlin .gt. 0.d0) then
            me = mlin
        else
            me = mg/(pmax*pmax*sq)
        end if
        sc = 2.d0*delta*me/(rho*b*b)
        vcrit = b*freq/st
        c0 = c0u
        if (c0 .lt. 0.d0) then
            if (circle) then
                re = b*vcrit/nu
                c0 = vtx_clat0_circle(re)
            else
                c0 = 1.1d0
            end if
        end if
!
!       half-waves; windows at the largest antinode or at all of them
        call vtx_regions(s, p, nreg, r1, r2, ia)
        jmax = 1
        do j = 2, nreg
            if (abs(p(ia(j))) .gt. abs(p(ia(jmax)))) jmax = j
        end do
        if (allant) then
            nsel = nreg
            sel(1:nreg) = [(j, j=1, nreg)]
        else
            nsel = 1
            sel(1) = jmax
        end if
        vma = vmean(zh(ia(jmax)))
!
!       fixed point on the amplitude
        yb = 0.d0
        conv = .false.
        do it = 1, 500
            num = 0.d0
            clat = 0.d0
            do k = 1, nsel
                j = sel(k)
                lb = vtx_lcorr(yb*abs(p(ia(j))))
                call vtx_window(s(ia(j)), lb*b, r1(j), r2(j), a1, b1)
                num = num+vtx_abs_int(s, p, a1, b1)
                vmj = vmean(zinterp(0.5d0*(a1+b1)))
                cj = vtx_clat(vcrit/vmj, c0)
                clat = max(clat, cj)
                if (j .eq. jmax) used = b1-a1
            end do
            kw = min(num/den, 0.6d0)
            ynew = kk*kw*clat/(st*st*sc)
            if (abs(ynew-yb) .le. 1.d-14*max(ynew, 1.d-300)) then
                conv = .true.
                yb = ynew
                exit
            end if
            yb = ynew
        end do
        if (.not. conv) call utmess('A', 'TOURBILLON_5', si=iord)
!
        etude = 'OUI'
        if (vcrit .gt. 1.25d0*vma) etude = 'NON'
        if (etude .eq. 'NON') yb = 0.d0
        fw = me*(2.d0*pi*freq)**2*yb*b
        ncyc = 0.d0
        if (etude .eq. 'OUI') ncyc = max(vtx_ncycles(tlife, freq, eps0, vcrit, 0.2d0*vma), nmin)
!
!       galloping
        vcg = 2.d0*sc*freq*b/ag
        galop = 'NON'
        if (vcg .le. 1.25d0*vma) galop = 'OUI'
        inter = 'NON'
        if (vcg .gt. 0.7d0*vcrit .and. vcg .lt. 1.5d0*vcrit) inter = 'OUI'
        call tbajli(resu, 23_8, nompar, [ordr(im), nreg], &
                    [freq, vcrit, vma, st, sc, me, clat, kk, kw, used, s(ia(jmax)), yb*b, &
                     fw, yb*b/pmax, ncyc, c0, ag, vcg], cbid, [etude, galop, inter], 0_8)
    end do
    call jedetr(lcell)
!
contains
!
!   mean wind velocity at the height z
    function vmean(z) result(v)
        real(kind=8), intent(in) :: z
        real(kind=8) :: v
!
        if (site) then
            call wnd_profile(z, vb, z0, zmin, co, ki, rho, .false., cr, v, iv, qp)
        else
            v = vmc
        end if
    end function vmean
!
!   height at the abscissa x of the chain
    function zinterp(x) result(z)
        real(kind=8), intent(in) :: x
        real(kind=8) :: z
        integer(kind=8) :: q
!
        do q = 1, n-2
            if (x .le. s(q+1)) exit
        end do
        z = zh(q)+(zh(q+1)-zh(q))*(x-s(q))/(s(q+1)-s(q))
    end function zinterp
!
end subroutine
