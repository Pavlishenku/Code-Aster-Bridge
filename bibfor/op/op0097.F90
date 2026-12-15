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
!
subroutine op0097()
!
    use cable_cate_module, only: cate_elem, cate_state, cate_init, cate_frame, cate_uniform, &
                                 cate_loaded, cate_profile, cate_shoot
    use listLoad_module, only: getNbLoadsFromList
!
    implicit none
!
! --------------------------------------------------------------------------------------------------
!
! POST_CABLE
!
! Tension and shape along the elements CABLE_CATENAIRE of a nonlinear result: the exact
! catenary of each element at its current chord (DEPL), under its weight and its
! distributed load FORCE_POUTRE (follower), rebuilt with the formulation of the element
! (cable_cate_module), FONC_MULT included.
!
! Points s_i = (i-1)/(n-1) L0 of unstrained arc; at each point:
!   - the position x1 + x(s), x1 the current first node;
!   - the tension vector N(s) (force of the part beyond s on the part before), its norm N
!     and its horizontal part H (normal to e_z = -g/|g|);
!   - FLECHE, the drop of the cable below the chord at the same horizontal abscissa
!     (zero for a vertical chord), and DEPORT, its offset along y = e_z x d/|d| (the frame
!     of the current chord, cate_frame), out of the vertical plane of the chord.
!
! --------------------------------------------------------------------------------------------------
!
#include "jeveux.h"
#include "asterc/getres.h"
#include "asterfort/carces.h"
#include "asterfort/cesexi.h"
#include "asterfort/cnocns.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/fointe.h"
#include "asterfort/getvid.h"
#include "asterfort/getvis.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/infniv.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jenuno.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/jexnum.h"
#include "asterfort/rcvale.h"
#include "asterfort/rs_get_listload.h"
#include "asterfort/rsadpa.h"
#include "asterfort/rsexch.h"
#include "asterfort/rsexpa.h"
#include "asterfort/rslesd.h"
#include "asterfort/rsorac.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/utmess.h"
!
    integer(kind=8), parameter :: nbpara = 15
    character(len=16), parameter :: nompar(nbpara) = (/ &
                                    'NUME_ORDRE      ', 'NUME_MAILLE     ', &
                                    'POINT           ', 'INST            ', &
                                    'ABSC            ', 'COOR_X          ', &
                                    'COOR_Y          ', 'COOR_Z          ', &
                                    'N               ', 'N_X             ', &
                                    'N_Y             ', 'N_Z             ', &
                                    'H               ', 'FLECHE          ', &
                                    'DEPORT          '/)
    character(len=3), parameter :: typpar(nbpara) = (/'I  ', 'I  ', 'I  ', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'R  ', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'R  ', 'R  ', 'R  '/)
    character(len=8), parameter :: nf(7) = (/'FX      ', 'FY      ', 'FZ      ', &
                                             'MX      ', 'MY      ', 'MZ      ', &
                                             'REP     '/)
    character(len=8), parameter :: ndepl(3) = (/'DX      ', 'DY      ', 'DZ      '/)
    character(len=8), parameter :: nelas(2) = (/'E       ', 'RHO     '/)
    character(len=8), parameter :: npesa(3) = (/'PESA_X  ', 'PESA_Y  ', 'PESA_Z  '/)
    character(len=8), parameter :: ncara(2) = (/'SECT    ', 'TENS    '/)
!
    character(len=8) :: resu, result, model, carael, chmat, mesh, k8b, vk(1), nommat
    character(len=8) :: charge, gd
    character(len=16) :: concep, k16bid, nomte
    character(len=19) :: cham, cns, cesc, cesm, cesf, llist, carte, ligrel
    character(len=19), parameter :: cnsva(2) = (/'&&OP0097.VITE     ', '&&OP0097.ACCE     '/)
    character(len=4), parameter :: nomva(2) = (/'VITE', 'ACCE'/)
    aster_logical :: lva(2)
    real(kind=8) :: va(3, 2, 2)
    character(len=24) :: grma, nomfct
    integer(kind=8) :: ifm, niv, nbret, nbord, iord, io, ncel, icel, numa, i, k, ier, ibid
    integer(kind=8) :: tord(1), npt, ncmp, idp(3), jcd, jcl, jmd, jml, jfd, jfl, iad, icc(2)
    integer(kind=8) :: icf(7), iexcit, nbchar, ich, iret, jinst, icodre(3), vint(3)
    real(kind=8) :: rbid, inst, fmul, x1(3), x2(3), u(3, 2), d(3), gv(3), gn, ez(3), ea, w
    real(kind=8) :: valres(2), car(2), fi(6), kk(3, 3), kw(6, 6), s, nv(3), xv(3), r(3), eh(3), ll
    real(kind=8) :: dz, a, vreal(12), rep
    complex(kind=8) :: cbid, vc(1)
    aster_logical :: lvert
    type(cate_elem) :: el, elc
    type(cate_state) :: st
    integer(kind=8), allocatable :: ordr(:), cells(:), nodes(:, :), nload(:)
    aster_logical, allocatable :: lfun(:), lloc(:), lwin(:)
    real(kind=8), allocatable :: qr(:, :), coef(:)
    character(len=8), allocatable :: qf(:, :)
    integer(kind=8), pointer :: gma(:) => null(), tyfe(:) => null(), cnx(:) => null()
    real(kind=8), pointer :: coor(:) => null(), nvl(:) => null(), vcar(:) => null()
    real(kind=8), pointer :: fv(:) => null()
    character(len=8), pointer :: nc(:) => null(), ccar(:) => null(), vmat(:) => null()
    character(len=8), pointer :: fc(:) => null(), fk(:) => null()
    character(len=24), pointer :: lname(:) => null(), lfunc(:) => null()
    aster_logical, pointer :: nlv(:) => null()
!
    call infmaj()
    call infniv(ifm, niv)
    call getres(resu, concep, k16bid)
    call getvid(' ', 'RESULTAT', scal=result, nbret=nbret)
    call getvtx(' ', 'GROUP_MA', scal=grma, nbret=nbret)
    npt = 11
    call getvis(' ', 'NB_POINT', scal=npt, nbret=nbret)
    call dismoi('MODELE', result, 'RESULTAT', repk=model)
    call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
    call dismoi('NOM_LIGREL', model, 'MODELE', repk=ligrel)
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
    call jeveuo(ligrel//'.TYFE', 'L', vi=tyfe)
    k8b = ' '
    rbid = 0.d0
    cbid = dcmplx(0.d0, 0.d0)
!
! - Orders
!
    call getvis(' ', 'NUME_ORDRE', nbval=0, nbret=nbret)
    if (nbret .lt. 0) then
        nbord = -nbret
        allocate (ordr(nbord))
        call getvis(' ', 'NUME_ORDRE', nbval=nbord, vect=ordr, nbret=nbret)
    else
        call rsorac(result, 'LONUTI', 0_8, rbid, k8b, cbid, rbid, k8b, tord, 1_8, ibid)
        nbord = tord(1)
        allocate (ordr(nbord))
        call rsorac(result, 'TOUT_ORDRE', 0_8, rbid, k8b, cbid, rbid, k8b, ordr, nbord, ibid)
    end if
!
! - Elements: CABLE_CATENAIRE only
!
    call jeexin(jexnom(mesh//'.GROUPEMA', grma), ier)
    if (ier .eq. 0) call utmess('F', 'CABLECATE_8', sk=grma)
    call jelira(jexnom(mesh//'.GROUPEMA', grma), 'LONUTI', ncel)
    call jeveuo(jexnom(mesh//'.GROUPEMA', grma), 'L', vi=gma)
    allocate (cells(ncel), nodes(2, ncel), nload(ncel), lfun(ncel), lloc(ncel), &
              lwin(ncel))
    allocate (qr(3, ncel), qf(3, ncel), coef(ncel))
    cells = gma(1:ncel)
    do icel = 1, ncel
        numa = cells(icel)
        nomte = ' '
        if (tyfe(numa) .gt. 0) call jenuno(jexnum('&CATA.TE.NOMTE', tyfe(numa)), nomte)
        if (nomte .ne. 'MECA_CABLE_CATE') call utmess('F', 'CABLECATE_9', &
                                                      sk=int_to_char8(numa))
        call jeveuo(jexnum(mesh//'.CONNEX', numa), 'L', vi=cnx)
        nodes(:, icel) = cnx(1:2)
    end do
!
    call tbcrsd(resu, 'G')
    call tbajpa(resu, nbpara, nompar, typpar)
    cns = '&&OP0097.DEPL'
    cesc = '&&OP0097.CARCABLE'
    cesm = '&&OP0097.CHAMPMAT'
    cesf = '&&OP0097.CHARGE'
!
    do io = 1, nbord
        iord = ordr(io)
        inst = 0.d0
        call rsexpa(result, 0_8, 'INST', iret)
        if (iret .ne. 0) then
            call rsadpa(result, 'L', 1_8, 'INST', iord, 0_8, sjv=jinst, styp=k8b)
            inst = zr(jinst)
        end if
!
! ----- Material and section of the order
!
        call rslesd(result, iord, model_=k8b, materi_=chmat, cara_elem_=carael)
        if (chmat .eq. ' ' .or. carael .eq. ' ') call utmess('F', 'CABLECATE_10', si=iord)
        call carces(carael//'.CARCABLE', 'ELEM', ' ', 'V', cesc, 'A', iret)
        call jeveuo(cesc//'.CESD', 'L', jcd)
        call jeveuo(cesc//'.CESL', 'L', jcl)
        call jeveuo(cesc//'.CESC', 'L', vk8=ccar)
        call jeveuo(cesc//'.CESV', 'L', vr=vcar)
        do k = 1, 2
            icc(k) = findloc(ccar, ncara(k), 1)
        end do
        call carces(chmat//'.CHAMP_MAT', 'ELEM', ' ', 'V', cesm, 'A', iret)
        call jeveuo(cesm//'.CESD', 'L', jmd)
        call jeveuo(cesm//'.CESL', 'L', jml)
        call jeveuo(cesm//'.CESV', 'L', vk8=vmat)
!
! ----- Distributed loads of the order (FORCE_POUTRE), FONC_MULT at INST
!
        nload = 0
        lfun = ASTER_FALSE
        lloc = ASTER_FALSE
        lwin = ASTER_FALSE
        qr = 0.d0
        qf = '&FOZERO'
        coef = 1.d0
        llist = ' '
        call rs_get_listload(result, iord, llist, iexcit)
        nbchar = 0
        if (llist .ne. ' ') call getNbLoadsFromList(llist, nbchar)
        if (nbchar .gt. 0) then
            call jeveuo(llist//'.LCHA', 'L', vk24=lname)
            call jeveuo(llist//'.FCHA', 'L', vk24=lfunc)
        end if
        do ich = 1, nbchar
            charge = lname(ich) (1:8)
            carte = charge//'.CHME.F1D1D'
            call jeexin(carte//'.DESC', iret)
            if (iret .eq. 0) cycle
            nomfct = lfunc(ich)
            fmul = 1.d0
            if (nomfct .ne. ' ') call fointe('F', nomfct, 1_8, ['INST'], [inst], fmul, ier)
            call dismoi('NOM_GD', carte, 'CARTE', repk=gd)
            call carces(carte, 'ELEM', ' ', 'V', cesf, 'A', iret)
            call jeveuo(cesf//'.CESD', 'L', jfd)
            call jeveuo(cesf//'.CESL', 'L', jfl)
            call jeveuo(cesf//'.CESC', 'L', vk8=fc)
            do k = 1, 7
                icf(k) = findloc(fc, nf(k), 1)
            end do
            if (gd .eq. 'FORC_R') then
                call jeveuo(cesf//'.CESV', 'L', vr=fv)
            else
                call jeveuo(cesf//'.CESV', 'L', vk8=fk)
            end if
            do icel = 1, ncel
                numa = cells(icel)
                iad = 0
                if (icf(1) .gt. 0) call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(1), iad)
                if (iad .le. 0) cycle
                nload(icel) = nload(icel)+1
                if (nload(icel) .gt. 1) call utmess('F', 'CABLECATE_11', &
                                                    sk=int_to_char8(numa), si=iord)
                coef(icel) = fmul
                if (gd .eq. 'FORC_R') then
                    do k = 1, 6
                        iad = 0
                        if (icf(k) .gt. 0) call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(k), iad)
                        if (iad .le. 0) cycle
                        if (k .le. 3) qr(k, icel) = fv(iad)
                        if (k .ge. 4 .and. fv(iad) .ne. 0.d0) call utmess('F', 'CABLECATE_6')
                    end do
                    rep = 0.d0
                    iad = 0
                    if (icf(7) .gt. 0) call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(7), iad)
                    if (iad .gt. 0) rep = abs(fv(iad))
                    if (rep .gt. 1.001d0) call utmess('F', 'CABLECATE_6')
                    lloc(icel) = rep .gt. 0.5d0
                else
                    lfun(icel) = ASTER_TRUE
                    do k = 1, 6
                        iad = 0
                        if (icf(k) .gt. 0) call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(k), iad)
                        if (iad .le. 0) cycle
                        if (k .le. 3) qf(k, icel) = fk(iad)
                        if (k .ge. 4 .and. fk(iad) .ne. '&FOZERO') call utmess('F', 'CABLECATE_6')
                    end do
                    iad = 0
                    if (icf(7) .gt. 0) call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(7), iad)
                    if (iad .gt. 0) then
                        lwin(icel) = fk(iad) .eq. 'VENT'
                        lloc(icel) = fk(iad) .eq. 'LOCAL'
                    end if
                end if
            end do
            call detrsd('CHAM_ELEM_S', cesf)
        end do
!
! ----- Displacements
!
        call rsexch(' ', result, 'DEPL', iord, cham, ier)
        if (ier .ne. 0) call utmess('F', 'CABLECATE_12', sk=result, si=iord)
        call cnocns(cham, 'V', cns)
        call jeveuo(cns//'.CNSC', 'L', vk8=nc)
        call jeveuo(cns//'.CNSV', 'L', vr=nvl)
        call jeveuo(cns//'.CNSL', 'L', vl=nlv)
        call jelira(cns//'.CNSC', 'LONMAX', ncmp)
        do k = 1, 3
            idp(k) = findloc(nc, ndepl(k), 1)
        end do
! velocities and accelerations, for the functions (dynamics)
        lva = ASTER_FALSE
        do k = 1, 2
            call rsexch(' ', result, nomva(k), iord, cham, ier)
            if (ier .eq. 0) then
                lva(k) = ASTER_TRUE
                call cnocns(cham, 'V', cnsva(k))
            end if
        end do
!
        do icel = 1, ncel
            numa = cells(icel)
! material and section, as the element reads them
            call cesexi('C', jmd, jml, numa, 1_8, 1_8, 1_8, iad)
            if (iad .le. 0) call utmess('F', 'CABLECATE_10', si=iord)
            nommat = vmat(iad)
            call rcvale(nommat, 'ELAS', 0_8, [k8b], [0.d0], 2_8, nelas, valres, icodre, 1_8)
            call rcvale(nommat, 'CABLE', 0_8, [k8b], [0.d0], 3_8, npesa, gv, icodre, 0_8)
            do k = 1, 3
                if (icodre(k) .ne. 0) gv(k) = 0.d0
            end do
            gn = norm2(gv)
            if (gn .le. 0.d0) call utmess('F', 'CABLECATE_1')
            ez = -gv/gn
            do k = 1, 2
                car(k) = 0.d0
                iad = 0
                if (icc(k) .gt. 0) call cesexi('C', jcd, jcl, numa, 1_8, 1_8, icc(k), iad)
                if (iad .gt. 0) car(k) = vcar(iad)
            end do
            if (car(2) .le. 0.d0) call utmess('F', 'CABLECATE_2')
            ea = valres(1)*car(1)
            w = valres(2)*car(1)*gn
! mesh state and current chord
            do i = 1, 2
                do k = 1, 3
                    u(k, i) = 0.d0
                    if (idp(k) .eq. 0) cycle
                    if (nlv((nodes(i, icel)-1)*ncmp+idp(k))) &
                        u(k, i) = nvl((nodes(i, icel)-1)*ncmp+idp(k))
                end do
            end do
            x1 = coor(3*(nodes(1, icel)-1)+1:3*nodes(1, icel))
            x2 = coor(3*(nodes(2, icel)-1)+1:3*nodes(2, icel))
            call cate_init(x1, x2, ez, ea, w, car(2), el)
            d = x2+u(:, 2)-x1-u(:, 1)
! state of the element
            if (nload(icel) .eq. 0) then
                call cate_uniform(el, ez, w, d, fi, kk, st, ier)
            else
                el%coef = coef(icel)
                if (lfun(icel)) then
                    el%lfunc = ASTER_TRUE
                    el%lwind = lwin(icel)
                    el%fname = qf(:, icel)
                    el%inst = inst
                    el%x1c = x1+u(:, 1)
                    el%dc = d
                    do k = 1, 2
                        if (lva(k)) call node_values(cnsva(k), nodes(:, icel), va(:, :, k))
                    end do
                    el%vit = va(:, :, 1)
                    el%acc = va(:, :, 2)
                    if (lloc(icel)) call cate_frame(el)
                else
                    el%qc = qr(:, icel)
                    if (lloc(icel)) then
                        call cate_frame(el)
                        el%qc = matmul(el%rl, el%qc)
                    end if
                end if
                if (lfun(icel)) then
                    call cate_shoot(el, d, fi, kw, st, ier)
                else
                    call cate_loaded(el, d, fi, kk, st, ier)
                end if
            end if
            if (ier .ne. 0) call utmess('F', 'CABLECATE_13', sk=int_to_char8(numa), si=iord)
! frame of the current chord
            elc = el
            elc%dm = d
            call cate_frame(elc)
            dz = dot_product(d, ez)
            eh = d-dz*ez
            ll = norm2(eh)
            lvert = ll .le. 1.d-10*norm2(d)
            if (.not. lvert) eh = eh/ll
            do i = 1, npt
                s = el%l0*dble(i-1)/dble(npt-1)
                call cate_profile(el, st, s, nv, xv)
                r = xv
                a = 0.d0
                if (.not. lvert) a = dz*dot_product(r, eh)/ll-dot_product(r, ez)
                vint(1) = iord
                vint(2) = numa
                vint(3) = i
                vreal(1) = inst
                vreal(2) = s
                vreal(3:5) = x1+u(:, 1)+r
                vreal(6) = norm2(nv)
                vreal(7:9) = nv
                vreal(10) = norm2(nv-dot_product(nv, ez)*ez)
                vreal(11) = a
                vreal(12) = dot_product(r, elc%rl(:, 2))
                call tbajli(resu, nbpara, nompar, vint, vreal, vc, vk, 0_8)
            end do
            if (niv .ge. 2) write (ifm, '(A,2I8,4ES16.8)') 'POST_CABLE ', iord, numa, &
                el%l0, norm2(st%n0), maxval(abs(xv-d)), norm2(d)
        end do
        call detrsd('CHAM_NO_S', cns)
        do k = 1, 2
            if (lva(k)) call detrsd('CHAM_NO_S', cnsva(k))
        end do
        call detrsd('CHAM_ELEM_S', cesc)
        call detrsd('CHAM_ELEM_S', cesm)
    end do
!
!
contains
!
    subroutine node_values(cnsz, nn, v)
! DX, DY, DZ of the simple nodal field cnsz at the nodes nn(2)
        character(len=19), intent(in) :: cnsz
        integer(kind=8), intent(in) :: nn(2)
        real(kind=8), intent(out) :: v(3, 2)
        character(len=8), pointer :: vc(:) => null()
        real(kind=8), pointer :: vv(:) => null()
        aster_logical, pointer :: vl(:) => null()
        integer(kind=8) :: nc2, ic, jn, jc
        call jeveuo(cnsz//'.CNSC', 'L', vk8=vc)
        call jeveuo(cnsz//'.CNSV', 'L', vr=vv)
        call jeveuo(cnsz//'.CNSL', 'L', vl=vl)
        call jelira(cnsz//'.CNSC', 'LONMAX', nc2)
        v = 0.d0
        do ic = 1, 3
            jc = findloc(vc, ndepl(ic), 1)
            if (jc .eq. 0) cycle
            do jn = 1, 2
                if (vl((nn(jn)-1)*nc2+jc)) v(ic, jn) = vv((nn(jn)-1)*nc2+jc)
            end do
        end do
    end subroutine node_values
!
end subroutine op0097
