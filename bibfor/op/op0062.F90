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

subroutine op0062()
    use wind_module, only: wnd_terrain, wnd_region, wnd_cprob, wnd_ki, wnd_profile
    use buffet_module, only: bft_strip, bft_length_u, bft_grid, bft_response, bft_peak, &
                             bft_aeroelastic
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_RAFALE
!
!     Spectral buffeting response of a bridge deck in the modal basis of
!     MODE_MECA (see buffet_module). The deck is the set of segment cells of
!     GROUP_MA, each one a strip at its midpoint; the wind blows along the
!     horizontal DIRECTION, global Z is up; mean speed, turbulence intensity
!     and length scales follow the EN 1991-1-4 profile of the site (same
!     keywords as CALC_VENT), I_w = RAPP_I_W I_u, L_w = RAPP_L_W L_u.
!     For each node and component of OBSERVATION (displacement, or a field by
!     element at nodes of the modes, EFGE_ELNO or SIEF_ELNO computed beforehand by
!     CALC_CHAMP, at the nodes of the cells of GROUP_MA) the table gives the standard
!     deviation of the fluctuating response (total, background, resonant),
!     its up-crossing rate, the peak factor of EN 1991-1-4 (B.4) over DUREE and
!     the peak fluctuation k_p sigma (the mean response is that of the mean
!     wind, to be computed apart).
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/celces.h"
#include "asterfort/cesexi.h"
#include "asterfort/cnocns.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/getelem.h"
#include "asterfort/getnode.h"
#include "asterfort/getvid.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/int_to_char8.h"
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
#include "blas/dgeev.h"
!
    character(len=8), parameter :: cmpn(6) = ['DX      ', 'DY      ', 'DZ      ', &
                                              'DRX     ', 'DRY     ', 'DRZ     ']
    character(len=8) :: resu, mode, mesh, k8b
    character(len=16) :: concep, nomcmd, annex, cat, region, oro, k16
    character(len=19) :: cham, cns
    character(len=24), parameter :: lcell = '&&OP0062.CELLS', lnode = '&&OP0062.NODES'
    character(len=24), parameter :: lcelo = '&&OP0062.CELLO'
    character(len=24) :: nompar(12)
    character(len=8) :: typpar(12)
    character(len=8), allocatable :: cmpo(:), ocmp(:)
    character(len=16), allocatable :: ocham(:)
    character(len=16) :: nomcha
    character(len=16), parameter :: kobs = 'OBSERVATION'
    character(len=24) :: valk(4)
    character(len=19) :: ces
    integer(kind=8) :: nco, jc, ipt, iad, jcesd, jcesl, iret
    integer(kind=8), pointer :: celo(:) => null()
    character(len=8), pointer :: cesc(:) => null()
    real(kind=8), pointer :: cesv(:) => null()
    real(kind=8), allocatable :: mgen(:)
    integer(kind=8) :: nbret, nbord, nm, im, iord, ncell, ic, numa, k, j, nocc, iocc, nn
    integer(kind=8) :: in, nr, r, ncmp, kchi, nlog, npm, ijv, icm, nc, info8
    integer(kind=8) :: tord(1)
    integer(kind=8), allocatable :: ordr(:), robs(:, :)
    integer(kind=8), pointer :: cells(:) => null(), nodes(:) => null(), cnx(:) => null()
    real(kind=8), pointer :: coor(:) => null(), cnsv(:) => null()
    character(len=8), pointer :: cnsc(:) => null()
    aster_logical, pointer :: cnsl(:) => null()
    integer(kind=8), pointer :: cnsd(:) => null()
    real(kind=8) :: vb0, vb, cdir, cseas, cprob, t, z0, zmin, co, ki, rho, dir(2), d(3), a(3)
    real(kind=8) :: rw, lw, b, c(6), coh(2, 2), dur, cr, vm, iv, qp, mid(3), dx(3), mg
    real(kind=8) :: nmin, nmax, rbid, v1(6), v2(6)
    real(kind=8), allocatable :: freq(:), om(:), zeta(:), amor(:), phi(:, :, :), psi(:, :)
    real(kind=8), allocatable :: cae(:, :), kae(:, :), grid(:), sig(:), sigb(:), nu(:)
    real(kind=8), allocatable :: nodv(:, :, :), sa(:, :), wr(:), wi(:), work(:)
    type(bft_strip), allocatable :: strips(:)
    logical :: ok, complex, vkarman, aeroel
    integer(kind=8) :: vibid(1)
    complex(kind=8) :: cbid(1)
    real(kind=8) :: vl(1, 1), vr(1, 1)
    blas_int :: b_n, b_lda, b_ldvl, b_ldvr, b_lwork, b_info
!
    call infmaj()
    call getres(resu, concep, nomcmd)
    rbid = 0.d0
    cbid(1) = dcmplx(0.d0, 0.d0)
    k8b = ' '
!
! - Site (as CALC_VENT)
!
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
        call getvr8(' ', 'Z_MIN', scal=zmin, nbret=nbret)
    end if
    call getvr8(' ', 'C_O', scal=co, nbret=nbret)
    call getvtx(' ', 'OROGRAPHIE', scal=oro, nbret=nbret)
    complex = oro .eq. 'COMPLEXE'
    ki = wnd_ki(annex, z0)
    call getvr8(' ', 'K_I', scal=ki, nbret=nbret)
    rho = 1.25d0
    if (annex .eq. 'FR') rho = 1.225d0
    call getvr8(' ', 'RHO', scal=rho, nbret=nbret)
!
! - Turbulence, aerodynamics
!
    dir = [1.d0, 0.d0]
    call getvr8(' ', 'DIRECTION', nbval=2, vect=dir, nbret=nbret)
    if (hypot(dir(1), dir(2)) .le. 0.d0) call utmess('F', 'RAFALE_1')
    d = [dir(1), dir(2), 0.d0]/hypot(dir(1), dir(2))
    a = [-d(2), d(1), 0.d0]
    call getvtx(' ', 'SPECTRE', scal=k16, nbret=nbret)
    vkarman = k16 .eq. 'VON_KARMAN'
    call getvr8(' ', 'RAPP_I_W', scal=rw, nbret=nbret)
    call getvr8(' ', 'RAPP_L_W', scal=lw, nbret=nbret)
    call getvr8(' ', 'C_UY', scal=coh(1, 1), nbret=nbret)
    call getvr8(' ', 'C_UZ', scal=coh(2, 1), nbret=nbret)
    call getvr8(' ', 'C_WY', scal=coh(1, 2), nbret=nbret)
    call getvr8(' ', 'C_WZ', scal=coh(2, 2), nbret=nbret)
    call getvr8(' ', 'LARGEUR', scal=b, nbret=nbret)
    call getvr8(' ', 'C_D', scal=c(1), nbret=nbret)
    call getvr8(' ', 'C_L', scal=c(2), nbret=nbret)
    call getvr8(' ', 'C_M', scal=c(3), nbret=nbret)
    call getvr8(' ', 'DC_D', scal=c(4), nbret=nbret)
    call getvr8(' ', 'DC_L', scal=c(5), nbret=nbret)
    call getvr8(' ', 'DC_M', scal=c(6), nbret=nbret)
    call getvtx(' ', 'ADMITTANCE', scal=k16, nbret=nbret)
    kchi = 0
    if (k16 .eq. 'SEARS') kchi = 1
    if (k16 .eq. 'LIEPMANN') kchi = 2
    call getvtx(' ', 'AEROELASTIQUE', scal=k16, nbret=nbret)
    aeroel = k16 .eq. 'OUI'
    call getvr8(' ', 'DUREE', scal=dur, nbret=nbret)
    call getvis(' ', 'NB_FREQ', scal=nlog, nbret=nbret)
    call getvis(' ', 'NB_FREQ_MODE', scal=npm, nbret=nbret)
!
! - Modes: frequencies, generalised masses, damping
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
    call getvr8(' ', 'AMOR_REDUIT', nbval=0, nbret=nn)
    nn = -nn
    allocate (amor(nn))
    call getvr8(' ', 'AMOR_REDUIT', nbval=nn, vect=amor, nbret=nbret)
    if (nn .ne. 1 .and. nn .ne. nm) call utmess('F', 'RAFALE_3', ni=2, vali=[nn, nm])
    allocate (freq(nm), om(nm), zeta(nm), mgen(nm))
!
    call rsexch('F', mode, 'DEPL', ordr(1), cham, nbret)
    call dismoi('NOM_MAILLA', cham, 'CHAMP', repk=mesh)
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
    call getelem(mesh, ' ', 1_8, 'F', lcell, ncell)
    call jeveuo(lcell, 'L', vi=cells)
!
! - Nodal values of the modes (unit modal mass) at every node: nodv(6, node, mode)
!
    call dismoi('NB_NO_MAILLA', mesh, 'MAILLAGE', repi=nn)
    allocate (nodv(6, nn, nm))
    nodv = 0.d0
    cns = '&&OP0062.CNS'
    do im = 1, nm
        iord = ordr(im)
        call rsadpa(mode, 'L', 1_8, 'FREQ', iord, 0_8, sjv=ijv)
        freq(im) = zr(ijv)
        call rsadpa(mode, 'L', 1_8, 'MASS_GENE', iord, 0_8, sjv=ijv)
        mg = zr(ijv)
        if (freq(im) .le. 0.d0 .or. mg .le. 0.d0) call utmess('F', 'RAFALE_4', si=iord)
        mgen(im) = mg
        om(im) = 2.d0*acos(-1.d0)*freq(im)
        zeta(im) = amor(min(im, size(amor)))
        call rsexch('F', mode, 'DEPL', iord, cham, nbret)
        call cnocns(cham, 'V', cns)
        call jeveuo(cns//'.CNSD', 'L', vi=cnsd)
        call jeveuo(cns//'.CNSC', 'L', vk8=cnsc)
        call jeveuo(cns//'.CNSV', 'L', vr=cnsv)
        call jeveuo(cns//'.CNSL', 'L', vl=cnsl)
        ncmp = cnsd(2)
        do k = 1, 6
            icm = findloc(cnsc(1:ncmp), cmpn(k), 1)
            if (icm .eq. 0) cycle
            do in = 1, nn
                j = (in-1)*ncmp+icm
                if (cnsl(j)) nodv(k, in, im) = cnsv(j)/sqrt(mg)
            end do
        end do
        call detrsd('CHAM_NO_S', cns)
    end do
!
! - Strips
!
    allocate (strips(ncell), phi(3, nm, ncell))
    do ic = 1, ncell
        numa = cells(ic)
        call jeveuo(jexnum(mesh//'.CONNEX', numa), 'L', vi=cnx)
        if (size(cnx) .lt. 2) call utmess('F', 'RAFALE_5', sk=int_to_char8(numa))
        do k = 1, 3
            dx(k) = coor(3*(cnx(2)-1)+k)-coor(3*(cnx(1)-1)+k)
            mid(k) = 0.5d0*(coor(3*(cnx(2)-1)+k)+coor(3*(cnx(1)-1)+k))
        end do
        strips(ic)%l = norm2(dx)
        strips(ic)%y = dot_product(mid, a)
        strips(ic)%z = mid(3)
        if (mid(3) .le. 0.d0) call utmess('F', 'VENT_4', sr=mid(3))
        call wnd_profile(mid(3), vb, z0, zmin, co, ki, rho, complex, cr, vm, iv, qp)
        strips(ic)%u = vm
        strips(ic)%sig = [iv*vm, rw*iv*vm]
        strips(ic)%scale = [1.d0, lw]*bft_length_u(mid(3), z0, zmin)
        do im = 1, nm
            v1 = 0.5d0*(nodv(:, cnx(1), im)+nodv(:, cnx(2), im))
            phi(1, im, ic) = dot_product(v1(1:3), d)
            phi(2, im, ic) = v1(3)
            phi(3, im, ic) = dot_product(v1(4:6), a)
        end do
    end do
!
! - Aeroelastic matrices, stability of the coupled system
!
    allocate (cae(nm, nm), kae(nm, nm))
    cae = 0.d0
    kae = 0.d0
    if (aeroel) then
        call bft_aeroelastic(strips, phi, rho, b, c, cae, kae)
        allocate (sa(2*nm, 2*nm), wr(2*nm), wi(2*nm), work(8*nm))
        sa = 0.d0
        do im = 1, nm
            sa(im, nm+im) = 1.d0
            sa(nm+im, im) = -om(im)**2
            sa(nm+im, nm+im) = -2.d0*zeta(im)*om(im)
        end do
        sa(nm+1:2*nm, 1:nm) = sa(nm+1:2*nm, 1:nm)-kae
        sa(nm+1:2*nm, nm+1:2*nm) = sa(nm+1:2*nm, nm+1:2*nm)-cae
        b_n = to_blas_int(2*nm)
        b_lda = b_n
        b_ldvl = 1
        b_ldvr = 1
        b_lwork = to_blas_int(8*nm)
        call dgeev('N', 'N', b_n, sa, b_lda, wr, wi, vl, b_ldvl, vr, b_ldvr, work, b_lwork, &
                   b_info)
        info8 = b_info
        if (info8 .ne. 0 .or. maxval(wr) .ge. 0.d0) call utmess('F', 'RAFALE_6')
        deallocate (sa, wr, wi, work)
    end if
!
! - Observed responses: robs(1:3, r) = node, component of DEPL (0 for an element
!   field), cell; psi(mode, r) the modal value for a unit modal mass
!
    call getfac('OBSERVATION', nocc)
    nr = 0
    allocate (robs(3, 0), psi(nm, 0), ocmp(0), ocham(0))
    do iocc = 1, nocc
        call getvtx('OBSERVATION', 'NOM_CHAM', iocc=iocc, scal=nomcha, nbret=nbret)
        call getnode(mesh, kobs, iocc, 'F', lnode, nn, elem_excl=ASTER_TRUE)
        call jeveuo(lnode, 'L', vi=nodes)
        call getvtx('OBSERVATION', 'NOM_CMP', iocc=iocc, nbval=0, nbret=nc)
        nc = -nc
        allocate (cmpo(nc))
        call getvtx('OBSERVATION', 'NOM_CMP', iocc=iocc, nbval=nc, vect=cmpo, nbret=nbret)
        if (nomcha .eq. 'DEPL') then
            do in = 1, nn
                do k = 1, nc
                    icm = findloc(cmpn, cmpo(k), 1)
                    if (icm .eq. 0) call utmess('F', 'RAFALE_7', sk=cmpo(k))
                    robs = reshape([robs, nodes(in), icm, 0_8], [3_8, nr+1])
                    psi = reshape([psi, nodv(icm, nodes(in), :)], [nm, nr+1])
                    ocmp = [ocmp, cmpo(k)]
                    ocham = [ocham, nomcha]
                    nr = nr+1
                end do
            end do
        else
            call getelem(mesh, 'OBSERVATION', iocc, 'F', lcelo, nco)
            call jeveuo(lcelo, 'L', vi=celo)
            j = nr
            do jc = 1, nco
                call jeveuo(jexnum(mesh//'.CONNEX', celo(jc)), 'L', vi=cnx)
                do in = 1, nn
                    ipt = findloc(cnx, nodes(in), 1)
                    if (ipt .eq. 0) cycle
                    do k = 1, nc
                        robs = reshape([robs, nodes(in), ipt, celo(jc)], [3_8, nr+1])
                        psi = reshape([psi, [(0.d0, im=1, nm)]], [nm, nr+1])
                        ocmp = [ocmp, cmpo(k)]
                        ocham = [ocham, nomcha]
                        nr = nr+1
                    end do
                end do
            end do
            if (nr .eq. j) call utmess('F', 'RAFALE_8')
! modal values of the element field
            ces = '&&OP0062.CES'
            do im = 1, nm
                call rsexch(' ', mode, nomcha, ordr(im), cham, iret)
                if (iret .ne. 0) call utmess('F', 'RAFALE_9', sk=nomcha, si=ordr(im))
                call celces(cham, 'V', ces)
                call jeveuo(ces//'.CESD', 'L', jcesd)
                call jeveuo(ces//'.CESL', 'L', jcesl)
                call jeveuo(ces//'.CESC', 'L', vk8=cesc)
                call jeveuo(ces//'.CESV', 'L', vr=cesv)
                do r = j+1, nr
                    icm = findloc(cesc, ocmp(r), 1)
                    iad = 0
                    if (icm .gt. 0) call cesexi('C', jcesd, jcesl, robs(3, r), robs(2, r), &
                                                1_8, icm, iad)
                    if (iad .le. 0) then
                        valk(1) = ocmp(r)
                        valk(2) = int_to_char8(robs(3, r))
                        call utmess('F', 'RAFALE_10', nk=2, valk=valk)
                    end if
                    psi(im, r) = cesv(iad)/sqrt(mgen(im))
                end do
                call detrsd('CHAM_ELEM_S', ces)
            end do
            call jedetr(lcelo)
        end if
        deallocate (cmpo)
        call jedetr(lnode)
    end do
!
! - Spectral response
!
    nmin = 0.02d0*minval(freq)
    nmax = 5.d0*maxval(freq)
    do ic = 1, ncell
        nmin = min(nmin, 1.d-6*strips(ic)%u/strips(ic)%scale(1))
        nmax = max(nmax, 1.d5*strips(ic)%u/strips(ic)%scale(2))
    end do
    call bft_grid(nmin, nmax, nlog, npm, freq, zeta, grid)
    allocate (sig(nr), sigb(nr), nu(nr))
    call bft_response(grid, om, zeta, cae, kae, strips, phi, rho, b, c, kchi, vkarman, coh, &
                      psi, sig, sigb, nu, ok)
    if (.not. ok) call utmess('F', 'RAFALE_6')
!
! - Table
!
    call tbcrsd(resu, 'G')
    call titre()
    nompar = [character(len=24) :: 'NOM_CHAM', 'NOEUD', 'MAILLE', 'NOM_CMP', 'SIGMA', &
              'SIGMA_FOND', 'SIGMA_RESO', 'NU', 'FACT_POINTE', 'VALE_POINTE', 'V_M', 'I_V']
    typpar = [character(len=8) :: 'K16', 'K8', 'K8', 'K8', 'R', 'R', 'R', 'R', 'R', 'R', 'R', &
              'R']
    call tbajpa(resu, 12_8, nompar, typpar)
    do r = 1, nr
        call wnd_profile(coor(3*(robs(1, r)-1)+3), vb, z0, zmin, co, ki, rho, complex, cr, vm, &
                         iv, qp)
        v2(1) = bft_peak(nu(r), dur)
        valk(1) = ocham(r)
        valk(2) = int_to_char8(robs(1, r))
        valk(3) = ' '
        if (robs(3, r) .gt. 0) valk(3) = int_to_char8(robs(3, r))
        valk(4) = ocmp(r)
        call tbajli(resu, 12_8, nompar, vibid, &
                    [sig(r), sigb(r), sqrt(max(sig(r)**2-sigb(r)**2, 0.d0)), nu(r), v2(1), &
                     v2(1)*sig(r), vm, iv], cbid, valk, 0_8)
    end do
    call jedetr(lcell)
!
end subroutine
