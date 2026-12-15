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

subroutine op0046()
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_ENVELOPPE
!
!     Envelope of a field over combinations of load cases, with the concomitant
!     components.
!
!     Each combination k of TABLE_COMB (CALC_COMB_EUROCODE, format INTERVALLE)
!     gives each case j an interval [a_kj_min, a_kj_max] of coefficients. At a
!     point p (node, or cell, point and sub-point) and for a component c, the
!     extremes of the combination are
!         max_k = sum_j max(a_kj_min v_j, a_kj_max v_j),
!         min_k = sum_j min(a_kj_min v_j, a_kj_max v_j),
!     v_j the value of c at p in case j: each coefficient takes its most
!     unfavourable value of the interval, independently. The envelope is the
!     extreme over the combinations; its concomitant components are the
!     combination of the same cases with the same coefficients:
!         w_c' = sum_j a_j v_j(c'),
!     so that the state given with an extreme is a consistent one (the forces
!     of one combination with one set of coefficients).
!
!     The cases are fields of results (NOM_CHAM; points: nodes, or cells,
!     points and sub-points) or tables (NOM_PARA: the real columns taken as
!     components; points: the rows, identified by PARA_CLE, e.g. the stations
!     of POST_BARRE).
!
! ----------------------------------------------------------------------
#include "asterf_types.h"
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/celces.h"
#include "asterfort/cesexi.h"
#include "asterfort/cnocns.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/exisd.h"
#include "asterfort/getvid.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/jedetr.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/rsexch.h"
#include "asterfort/rsorac.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/tbexip.h"
#include "asterfort/tbexve.h"
#include "asterfort/titre.h"
#include "asterfort/utmess.h"
!
    character(len=8) :: resu, tabl, result, mesh, k8b, tcase, resref
    character(len=19) :: chref, sref
    integer(kind=8) :: nref, lv, lr
    real(kind=8), pointer :: v1(:) => null(), v2(:) => null()
    aster_logical, pointer :: l1(:) => null(), l2(:) => null()
    integer(kind=8), pointer :: d1(:) => null(), d2(:) => null()
    character(len=16) :: cmp
    character(len=16) :: concep, nomcmd, nomcha
    character(len=19) :: cham, tmp
    character(len=24) :: sit, kname
    character(len=3) :: ktyp
    character(len=24), allocatable :: tcomb(:), tcas(:), tsit(:), comb(:), cname(:)
    character(len=24), allocatable :: nompar(:), vk(:), grps(:)
    character(len=8), allocatable :: typpar(:)
    character(len=16), allocatable :: cmps(:), cmpe(:), keys(:)
    character(len=8), allocatable :: ktypes(:)
    character(len=19), allocatable :: sfield(:)
    integer(kind=8) :: ncas, nk, nt, iocc, nbret, ii, jj, kk, iret, nord, tord(1), ncmp, nenv
    integer(kind=8) :: icm, nent, ient, ipt, ispt, npt, nspt, ie, numa, iad, ng, ig, nn, ncol
    integer(kind=8) :: kmax, kmin, nfix, nrow, nkey, nik, nrk, ir
    integer(kind=8), allocatable :: kvi(:, :), rows(:)
    real(kind=8), allocatable :: tv(:, :, :), kvr(:, :)
    integer(kind=8), allocatable :: jd(:), jl(:), jv(:), map(:, :), ent(:), ienv(:), vi(:)
    real(kind=8) :: rbid, inst, s, smax, smin
    real(kind=8), allocatable :: tmin(:), tmax(:), amin(:, :), amax(:, :), v(:, :)
    real(kind=8), allocatable :: amx(:), amn(:), bmx(:), bmn(:), vr(:)
    complex(kind=8) :: cbid
    logical :: nodal, defined, ltab
    aster_logical :: exist
    character(len=8), pointer :: sc(:) => null()
    integer(kind=8), pointer :: grp(:) => null()
    character(len=24), pointer :: kv(:) => null()
!
    call infmaj()
    call getres(resu, concep, nomcmd)
    call getvid(' ', 'TABLE_COMB', scal=tabl, nbret=nbret)
    call getvtx(' ', 'NOM_CHAM', scal=nomcha, nbret=nbret)
    sit = ' '
    call getvtx(' ', 'SITUATION', scal=sit, nbret=nbret)
    k8b = ' '
    rbid = 0.d0
    cbid = dcmplx(0.d0, 0.d0)
!
! - Combinations: intervals of the coefficients of the cases
!
    call tbexip(tabl, 'COEF_MAXI', exist, ktyp)
    if (.not. exist) call utmess('F', 'ENVELOPPE_1', sk=tabl)
    tmp = '&&OP0046.TB'
    call tbexve(tabl, 'NOM_COMB', tmp, 'V', nt, ktyp)
    call jeveuo(tmp, 'L', vk24=kv)
    tcomb = kv(1:nt)
    call jedetr(tmp)
    call tbexve(tabl, 'NOM_CAS', tmp, 'V', nt, ktyp)
    call jeveuo(tmp, 'L', vk24=kv)
    tcas = kv(1:nt)
    call jedetr(tmp)
    call read_real('COEF_MINI', tmin)
    call read_real('COEF_MAXI', tmax)
    allocate (tsit(nt))
    tsit = ' '
    call tbexip(tabl, 'SITUATION', exist, ktyp)
    if (exist) then
        call tbexve(tabl, 'SITUATION', tmp, 'V', nt, ktyp)
        call jeveuo(tmp, 'L', vk24=kv)
        tsit = kv(1:nt)
        call jedetr(tmp)
    end if
!
! - Cases
!
    call getfac('AFFE', ncas)
    allocate (cname(ncas), sfield(ncas), jd(ncas), jl(ncas), jv(ncas))
    do iocc = 1, ncas
        call getvtx('AFFE', 'NOM_CAS', iocc=iocc, scal=cname(iocc), nbret=nbret)
        if (findloc(cname(1:iocc-1), cname(iocc), 1) .ne. 0) &
            call utmess('F', 'ENVELOPPE_2', sk=cname(iocc))
    end do
    nk = 0
    allocate (comb(0), amin(ncas, 0), amax(ncas, 0))
    do ii = 1, nt
        if (sit .ne. ' ' .and. tsit(ii) .ne. sit) cycle
        jj = findloc(cname, tcas(ii), 1)
        if (jj .eq. 0) call utmess('F', 'ENVELOPPE_3', nk=2, valk=[tcas(ii), tcomb(ii)])
        kk = findloc(comb, tcomb(ii), 1)
        if (kk .eq. 0) then
            comb = [comb, tcomb(ii)]
            nk = nk+1
            amin = reshape([amin, [(0.d0, iocc=1, ncas)]], [ncas, nk])
            amax = reshape([amax, [(0.d0, iocc=1, ncas)]], [ncas, nk])
            kk = nk
        end if
        amin(jj, kk) = min(tmin(ii), tmax(ii))
        amax(jj, kk) = max(tmin(ii), tmax(ii))
    end do
    if (nk .eq. 0) call utmess('F', 'ENVELOPPE_4', sk=sit)
!
! - Tables of the cases, or fields in simple form; components of the first one
!
    call getvid('AFFE', 'TABLE', iocc=1, scal=tcase, nbret=nbret)
    ltab = nbret .eq. 1
    nodal = .false.
    if (ltab) then
        call read_tables()
    else
        call getvtx(' ', 'NOM_CHAM', nbval=0, nbret=nn)
        if (nn .eq. 0) call utmess('F', 'ENVELOPPE_10')
    end if
    do iocc = 1, ncas
        if (ltab) exit
        call getvid('AFFE', 'RESULTAT', iocc=iocc, scal=result, nbret=nbret)
        if (nbret .eq. 0) call utmess('F', 'ENVELOPPE_11', sk=cname(iocc))
        call rsorac(result, 'DERNIER', 0_8, rbid, k8b, cbid, rbid, k8b, tord, 1_8, nbret)
        nord = tord(1)
        call getvis('AFFE', 'NUME_ORDRE', iocc=iocc, scal=nord, nbret=nbret)
        call getvr8('AFFE', 'INST', iocc=iocc, scal=inst, nbret=nbret)
        if (nbret .eq. 1) then
            call rsorac(result, 'INST', 0_8, inst, k8b, cbid, 1.d-6, 'RELATIF', tord, 1_8, nn)
            if (nn .ne. 1) call utmess('F', 'ENVELOPPE_5', sk=cname(iocc), sr=inst)
            nord = tord(1)
        end if
        call rsexch(' ', result, nomcha, nord, cham, iret)
        if (iret .ne. 0) call utmess('F', 'ENVELOPPE_6', si=nord, nk=2, &
                                     valk=[character(len=24) :: cname(iocc), nomcha])
        if (iocc .eq. 1) call dismoi('NOM_MAILLA', cham, 'CHAMP', repk=mesh)
        call exisd('CHAM_NO', cham, iret)
        if (iocc .eq. 1) nodal = iret .ne. 0
        if ((iret .ne. 0) .neqv. nodal) call utmess('F', 'ENVELOPPE_7', sk=cname(iocc))
        write (sfield(iocc), '(A,I4.4)') '&&OP0046.S', iocc
!       field of reference subtracted (same layout)
        call getvid('AFFE', 'RESULTAT_REFE', iocc=iocc, scal=resref, nbret=nref)
        if (nref .eq. 1) then
            call rsorac(resref, 'DERNIER', 0_8, rbid, k8b, cbid, rbid, k8b, tord, 1_8, nbret)
            nord = tord(1)
            call getvis('AFFE', 'NUME_ORDRE_REFE', iocc=iocc, scal=nord, nbret=nbret)
            call getvr8('AFFE', 'INST_REFE', iocc=iocc, scal=inst, nbret=nbret)
            if (nbret .eq. 1) then
                call rsorac(resref, 'INST', 0_8, inst, k8b, cbid, 1.d-6, 'RELATIF', tord, &
                            1_8, nn)
                if (nn .ne. 1) call utmess('F', 'ENVELOPPE_5', sk=cname(iocc), sr=inst)
                nord = tord(1)
            end if
            call rsexch(' ', resref, nomcha, nord, chref, iret)
            if (iret .ne. 0) call utmess('F', 'ENVELOPPE_6', si=nord, nk=2, &
                                         valk=[character(len=24) :: cname(iocc), nomcha])
            sref = '&&OP0046.REFE'
            if (nodal) then
                call cnocns(cham, 'V', sfield(iocc))
                call cnocns(chref, 'V', sref)
                call jeveuo(sfield(iocc)//'.CNSD', 'L', vi=d1)
                call jeveuo(sref//'.CNSD', 'L', vi=d2)
                call jeveuo(sfield(iocc)//'.CNSL', 'L', vl=l1)
                call jeveuo(sref//'.CNSL', 'L', vl=l2)
                call jeveuo(sfield(iocc)//'.CNSV', 'E', vr=v1)
                call jeveuo(sref//'.CNSV', 'L', vr=v2)
                call jelira(sfield(iocc)//'.CNSV', 'LONMAX', lv)
                call jelira(sref//'.CNSV', 'LONMAX', lr)
            else
                call celces(cham, 'V', sfield(iocc))
                call celces(chref, 'V', sref)
                call jeveuo(sfield(iocc)//'.CESD', 'L', vi=d1)
                call jeveuo(sref//'.CESD', 'L', vi=d2)
                call jeveuo(sfield(iocc)//'.CESL', 'L', vl=l1)
                call jeveuo(sref//'.CESL', 'L', vl=l2)
                call jeveuo(sfield(iocc)//'.CESV', 'E', vr=v1)
                call jeveuo(sref//'.CESV', 'L', vr=v2)
                call jelira(sfield(iocc)//'.CESV', 'LONMAX', lv)
                call jelira(sref//'.CESV', 'LONMAX', lr)
            end if
            if (lv .ne. lr .or. size(d1) .ne. size(d2)) &
                call utmess('F', 'ENVELOPPE_15', sk=cname(iocc))
            if (any(d1 .ne. d2) .or. any(l1 .neqv. l2)) &
                call utmess('F', 'ENVELOPPE_15', sk=cname(iocc))
            v1(1:lv) = v1(1:lv)-v2(1:lv)
            if (nodal) call detrsd('CHAM_NO_S', sref)
            if (.not. nodal) call detrsd('CHAM_ELEM_S', sref)
        end if
        if (nodal) then
            if (nref .eq. 0) call cnocns(cham, 'V', sfield(iocc))
            call jeveuo(sfield(iocc)//'.CNSD', 'L', jd(iocc))
            call jeveuo(sfield(iocc)//'.CNSL', 'L', jl(iocc))
            call jeveuo(sfield(iocc)//'.CNSV', 'L', jv(iocc))
            call jeveuo(sfield(iocc)//'.CNSC', 'L', vk8=sc)
            call jelira(sfield(iocc)//'.CNSC', 'LONMAX', nn)
        else
            if (nref .eq. 0) call celces(cham, 'V', sfield(iocc))
            call jeveuo(sfield(iocc)//'.CESD', 'L', jd(iocc))
            call jeveuo(sfield(iocc)//'.CESL', 'L', jl(iocc))
            call jeveuo(sfield(iocc)//'.CESV', 'L', jv(iocc))
            call jeveuo(sfield(iocc)//'.CESC', 'L', vk8=sc)
            call jelira(sfield(iocc)//'.CESC', 'LONMAX', nn)
        end if
        if (iocc .eq. 1) then
            cmps = [character(len=16) :: sc(1:nn)]
            ncmp = nn
            allocate (map(ncmp, ncas))
        end if
        do icm = 1, ncmp
            map(icm, iocc) = findloc(sc(1:nn), cmps(icm) (1:8), 1)
        end do
    end do
!
! - Enveloped components (default: all)
!
    call getvtx(' ', 'NOM_CMP', nbval=0, nbret=nn)
    if (nn .eq. 0) then
        nenv = ncmp
        ienv = [(icm, icm=1, ncmp)]
    else
        nn = -nn
        allocate (cmpe(nn))
        call getvtx(' ', 'NOM_CMP', nbval=nn, vect=cmpe, nbret=nn)
        nenv = nn
        allocate (ienv(nn))
        do ii = 1, nn
            ienv(ii) = findloc(cmps, cmpe(ii), 1)
            if (ienv(ii) .eq. 0) call utmess('F', 'ENVELOPPE_8', nk=2, &
                                             valk=[character(len=24) :: cmpe(ii), nomcha])
        end do
    end if
!
! - Entities: nodes (GROUP_NO) or cells (GROUP_MA), default all
!
    ng = 0
    if (ltab) then
        nent = nrow
    else if (nodal) then
        nent = zi(jd(1)-1+1)
        kname = mesh//'.GROUPENO'
        call getvtx(' ', 'GROUP_NO', nbval=0, nbret=ng)
    else
        nent = zi(jd(1)-1+1)
        kname = mesh//'.GROUPEMA'
        call getvtx(' ', 'GROUP_MA', nbval=0, nbret=ng)
    end if
    if (ng .eq. 0 .or. ltab) then
        ent = [(ie, ie=1, nent)]
    else
        ng = -ng
        allocate (grps(ng), ent(0))
        call getvtx(' ', merge('GROUP_NO', 'GROUP_MA', nodal), nbval=ng, vect=grps, nbret=ng)
        do ig = 1, ng
            call jeexin(jexnom(kname, grps(ig)), iret)
            if (iret .eq. 0) call utmess('F', 'ENVELOPPE_9', nk=2, &
                                         valk=[character(len=24) :: grps(ig), mesh])
            call jelira(jexnom(kname, grps(ig)), 'LONUTI', nn)
            call jeveuo(jexnom(kname, grps(ig)), 'L', vi=grp)
            do ii = 1, nn
                if (findloc(ent, grp(ii), 1) .eq. 0) ent = [ent, grp(ii)]
            end do
        end do
    end if
!
! - Table
!
    call tbcrsd(resu, 'G')
    call titre()
    nrk = 0
    if (ltab) then
        nompar = [character(len=24) :: keys]
        typpar = [character(len=8) :: ktypes]
        nrk = count(ktypes .eq. 'R')
    else if (nodal) then
        nompar = [character(len=24) :: 'NUME_NOEUD']
        typpar = [character(len=8) :: 'I']
    else
        nompar = [character(len=24) :: 'NUME_MAILLE', 'POINT', 'SOUS_POINT']
        typpar = [character(len=8) :: 'I', 'I', 'I']
    end if
    nfix = size(nompar)
    nompar = [character(len=24) :: nompar, 'NOM_CMP', 'EXTREMUM', 'VALE', 'NOM_COMB', cmps]
    typpar = [character(len=8) :: typpar, 'K16', 'K8', 'R', 'K24', &
              [character(len=8) ::('R', icm=1, ncmp)]]
    ncol = size(nompar)
    call tbajpa(resu, ncol, nompar, typpar)
    allocate (v(ncmp, ncas), amx(ncas), amn(ncas), bmx(ncas), bmn(ncas), vr(nrk+1+ncmp))
    nik = nfix-nrk
    allocate (vi(max(nik, 1_8)), vk(3))
!
! - Envelope
!
    do ie = 1, size(ent)
        numa = ent(ie)
        npt = 1
        nspt = 1
        if (.not. nodal .and. .not. ltab) then
            npt = zi(jd(1)-1+5+4*(numa-1)+1)
            nspt = zi(jd(1)-1+5+4*(numa-1)+2)
        end if
        do ipt = 1, npt
            do ispt = 1, nspt
                v = 0.d0
                defined = .false.
                if (ltab) then
                    v = tv(numa, :, :)
                    defined = .true.
                end if
                do jj = 1, ncas
                    if (ltab) exit
                    do icm = 1, ncmp
                        if (map(icm, jj) .eq. 0) cycle
                        if (nodal) then
                            nn = zi(jd(jj)-1+2)
                            iad = (numa-1)*nn+map(icm, jj)
                            if (.not. zl(jl(jj)-1+iad)) cycle
                        else
                            call cesexi('C', jd(jj), jl(jj), numa, ipt, ispt, map(icm, jj), iad)
                            if (iad .le. 0) cycle
                        end if
                        v(icm, jj) = zr(jv(jj)-1+iad)
                        defined = .true.
                    end do
                end do
                if (.not. defined) cycle
                if (ltab) then
                    ii = 0
                    jj = 0
                    do kk = 1, nkey
                        if (ktypes(kk) .eq. 'I') then
                            ii = ii+1
                            vi(ii) = kvi(numa, kk)
                        else
                            jj = jj+1
                            vr(jj) = kvr(numa, kk)
                        end if
                    end do
                else if (nodal) then
                    vi(1) = numa
                else
                    vi = [numa, ipt, ispt]
                end if
                do ii = 1, nenv
                    icm = ienv(ii)
                    smax = -huge(1.d0)
                    smin = huge(1.d0)
                    kmax = 1
                    kmin = 1
                    do kk = 1, nk
                        do jj = 1, ncas
                            if (amax(jj, kk)*v(icm, jj) .ge. amin(jj, kk)*v(icm, jj)) then
                                amx(jj) = amax(jj, kk)
                                amn(jj) = amin(jj, kk)
                            else
                                amx(jj) = amin(jj, kk)
                                amn(jj) = amax(jj, kk)
                            end if
                        end do
                        s = dot_product(amx, v(icm, :))
                        if (s .gt. smax) then
                            smax = s
                            kmax = kk
                            bmx = amx
                        end if
                        s = dot_product(amn, v(icm, :))
                        if (s .lt. smin) then
                            smin = s
                            kmin = kk
                            bmn = amn
                        end if
                    end do
                    cmp = cmps(icm)
                    vr(nrk+1) = smax
                    vr(nrk+2:) = matmul(v, bmx)
                    vk = [character(len=24) :: cmp, 'MAX', comb(kmax)]
                    call tbajli(resu, ncol, nompar, vi, vr, [cbid], vk, 0_8)
                    vr(nrk+1) = smin
                    vr(nrk+2:) = matmul(v, bmn)
                    vk = [character(len=24) :: cmp, 'MIN', comb(kmin)]
                    call tbajli(resu, ncol, nompar, vi, vr, [cbid], vk, 0_8)
                end do
            end do
        end do
    end do
!
    do iocc = 1, ncas
        if (ltab) exit
        if (nodal) then
            call detrsd('CHAM_NO_S', sfield(iocc))
        else
            call detrsd('CHAM_ELEM_S', sfield(iocc))
        end if
    end do
!
contains
!
    subroutine read_real(para, vals)
! A real column of TABLE_COMB.
        character(len=*), intent(in) :: para
        real(kind=8), allocatable, intent(out) :: vals(:)
        real(kind=8), pointer :: rv(:) => null()
        integer(kind=8) :: n
        call tbexve(tabl, para, tmp, 'V', n, ktyp)
        call jeveuo(tmp, 'L', vr=rv)
        vals = rv(1:n)
        call jedetr(tmp)
    end subroutine read_real
!
    subroutine read_tables()
! Cases given as tables: NOM_PARA (real columns) are the components, the rows the
! points (rows of NUME_ORDRE only, if given); PARA_CLE (integer or real columns)
! identify the rows and must agree between the tables.
        integer(kind=8) :: io, n, ic, ik, r1, iord
        character(len=3) :: ty
        aster_logical :: ex
        integer(kind=8), pointer :: iv(:) => null()
        real(kind=8), pointer :: rv(:) => null()
        call getvtx(' ', 'NOM_PARA', nbval=0, nbret=n)
        if (n .eq. 0) call utmess('F', 'ENVELOPPE_12')
        n = -n
        allocate (cmps(n))
        call getvtx(' ', 'NOM_PARA', nbval=n, vect=cmps, nbret=n)
        ncmp = n
        call getvtx(' ', 'PARA_CLE', nbval=0, nbret=n)
        nkey = -n
        allocate (keys(nkey), ktypes(nkey))
        if (nkey .gt. 0) call getvtx(' ', 'PARA_CLE', nbval=nkey, vect=keys, nbret=n)
        do io = 1, ncas
            call getvid('AFFE', 'TABLE', iocc=io, scal=tcase, nbret=n)
            if (n .eq. 0) call utmess('F', 'ENVELOPPE_11', sk=cname(io))
! rows
            call getvis('AFFE', 'NUME_ORDRE', iocc=io, scal=iord, nbret=n)
            if (n .eq. 1) then
                call tbexip(tcase, 'NUME_ORDRE', ex, ty)
                if (.not. ex) call utmess('F', 'ENVELOPPE_13', nk=2, &
                                          valk=[character(len=24) :: cname(io), 'NUME_ORDRE'])
                call tbexve(tcase, 'NUME_ORDRE', tmp, 'V', n, ty)
                call jeveuo(tmp, 'L', vi=iv)
                rows = pack([(r1, r1=1, n)], iv(1:n) .eq. iord)
                call jedetr(tmp)
            else
                call tbexve(tcase, cmps(1), tmp, 'V', n, ty)
                rows = [(r1, r1=1, n)]
                call jedetr(tmp)
            end if
            if (io .eq. 1) then
                nrow = size(rows)
                allocate (tv(nrow, ncmp, ncas), kvi(nrow, nkey), kvr(nrow, nkey))
                kvi = 0
                kvr = 0.d0
            else if (size(rows) .ne. nrow) then
                call utmess('F', 'ENVELOPPE_14', sk=cname(io))
            end if
! components
            do ic = 1, ncmp
                call tbexip(tcase, cmps(ic), ex, ty)
                if (.not. ex .or. ty(1:1) .ne. 'R') &
                    call utmess('F', 'ENVELOPPE_13', nk=2, &
                                valk=[character(len=24) :: cname(io), cmps(ic)])
                call tbexve(tcase, cmps(ic), tmp, 'V', n, ty)
                call jeveuo(tmp, 'L', vr=rv)
                tv(:, ic, io) = rv(rows)
                call jedetr(tmp)
            end do
! keys
            do ik = 1, nkey
                call tbexip(tcase, keys(ik), ex, ty)
                if (.not. ex .or. (ty(1:1) .ne. 'I' .and. ty(1:1) .ne. 'R')) &
                    call utmess('F', 'ENVELOPPE_13', nk=2, &
                                valk=[character(len=24) :: cname(io), keys(ik)])
                ktypes(ik) = ty(1:1)
                call tbexve(tcase, keys(ik), tmp, 'V', n, ty)
                if (ty(1:1) .eq. 'I') then
                    call jeveuo(tmp, 'L', vi=iv)
                    if (io .eq. 1) kvi(:, ik) = iv(rows)
                    if (any(kvi(:, ik) .ne. iv(rows))) &
                        call utmess('F', 'ENVELOPPE_14', sk=cname(io))
                else
                    call jeveuo(tmp, 'L', vr=rv)
                    if (io .eq. 1) kvr(:, ik) = rv(rows)
                    if (any(abs(kvr(:, ik)-rv(rows)) .gt. 1.d-9*max(1.d0, abs(kvr(:, ik))))) &
                        call utmess('F', 'ENVELOPPE_14', sk=cname(io))
                end if
                call jedetr(tmp)
            end do
        end do
    end subroutine read_tables
!
end subroutine op0046
