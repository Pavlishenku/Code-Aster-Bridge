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

subroutine op0013()
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_MODULE_ERNST
!
!     Ernst's equivalent modulus of the cable elements (BARRE, CABLE) of
!     a group, at the tension state of a result.
!
!     A stay of chord Lc, of horizontal projection l (normal to gravity),
!     of section A and weight w = rho A g per unit length, under the
!     tension T (stress sigma = T / A), behaves along its chord as the
!     elastic bar in series with its sag spring:
!         Lc / (E_t A) = Lc / (E A) + (w l)^2 Lc / (12 T^3),
!     i.e. the tangent modulus
!         E_t = E / (1 + (gamma l)^2 E / (12 sigma^3)),  gamma = rho g;
!     between the states sigma1 and sigma2 (NUME_ORDRE_FIN), the secant
!     modulus
!         E_s = E / (1 + (gamma l)^2 (sigma1 + sigma2) E / (24 sigma1^2 sigma2^2)).
!     The sag parameter chi = w l / T measures the approximation: the error
!     of E_t on the chord stiffness of the elastic catenary is about
!     chi^2 / 5 (alarm above CHI_MAXI).
!
!     The chord is taken on the deformed geometry (mesh + DEPL) or on the
!     initial one (GEOMETRIE). N of SIEF_ELGA is the tension of a BARRE;
!     for a CABLE (Green strain on the mesh length Lm) the true tension is
!     T = N Lc / Lm.
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterc/r8prem.h"
#include "asterfort/carces.h"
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
#include "asterfort/int_to_char8.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jenuno.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/jexnum.h"
#include "asterfort/rcvale.h"
#include "asterfort/rsexch.h"
#include "asterfort/rsorac.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/utmess.h"
!
    integer(kind=8), parameter :: nbpara = 13
    character(len=16), parameter :: nompar(nbpara) = (/ &
                                    'NUME_MAILLE     ', 'L_CORDE         ', &
                                    'L_HORIZ         ', 'TENSION         ', &
                                    'CHI             ', 'E               ', &
                                    'NU              ', 'RHO             ', &
                                    'ALPHA           ', 'E_TANG          ', &
                                    'NUME_ORDRE      ', 'TENSION_FIN     ', &
                                    'E_SECANT        '/)
    character(len=3), parameter :: typpar(nbpara) = (/'I  ', 'R  ', 'R  ', 'R  ', 'R  ', &
                                                      'R  ', 'R  ', 'R  ', 'R  ', 'R  ', &
                                                      'I  ', 'R  ', 'R  '/)
    character(len=8), parameter :: ndepl(3) = (/'DX      ', 'DY      ', 'DZ      '/)
!
    character(len=8) :: resu, result, carael, chmat, model, mesh, k8b, nommat, nomma
    character(len=16) :: concep, k16bid, geom, nomte, nomres(4)
    character(len=19) :: ligrel, cesb, cesc, cesm
    character(len=24) :: grma
    integer(kind=8) :: nbret, ncel, icel, numa, iad, iret, ibid, tord(1), nbord
    integer(kind=8) :: iord, iordf, nalarm
    integer(kind=8) :: jbd, jbl, jcd, jcl, jmd, jml, iba, icb, icodre(4)
    integer(kind=8) :: vint(2)
    real(kind=8) :: rbid, grav, dirg(3), chimax, e, valres(4), gam
    real(kind=8) :: sig(2), chi, et, es, vreal(11)
    complex(kind=8) :: cbid
    logical :: secant
    integer(kind=8), allocatable :: ordr(:), cnod(:, :)
    real(kind=8), allocatable :: area(:), mat(:, :), lm(:), lc(:, :), lh(:, :), t(:, :)
    logical, allocatable :: cable(:)
    integer(kind=8), pointer :: gma(:) => null(), tyfe(:) => null(), cnx(:) => null()
    real(kind=8), pointer :: coor(:) => null(), vb(:) => null(), vc(:) => null()
    character(len=8), pointer :: cb(:) => null(), cc(:) => null(), vmat(:) => null()
!
    call infmaj()
    call getres(resu, concep, k16bid)
    call getvid(' ', 'RESULTAT', scal=result, nbret=nbret)
    call getvid(' ', 'CARA_ELEM', scal=carael, nbret=nbret)
    call getvid(' ', 'CHAM_MATER', scal=chmat, nbret=nbret)
    call getvtx(' ', 'GROUP_MA', scal=grma, nbret=nbret)
    call getvtx(' ', 'GEOMETRIE', scal=geom, nbret=nbret)
    call getvr8(' ', 'CHI_MAXI', scal=chimax, nbret=nbret)
    call getvr8('PESANTEUR', 'GRAVITE', iocc=1, scal=grav, nbret=nbret)
    call getvr8('PESANTEUR', 'DIRECTION', iocc=1, nbval=3, vect=dirg, nbret=nbret)
    if (norm2(dirg) .le. r8prem()) call utmess('F', 'ERNST_1')
    dirg = dirg/norm2(dirg)
    call dismoi('MODELE', result, 'RESULTAT', repk=model)
    call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
    call dismoi('NOM_LIGREL', model, 'MODELE', repk=ligrel)
    call jeveuo(ligrel//'.TYFE', 'L', vi=tyfe)
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
    k8b = ' '
    rbid = 0.d0
    cbid = dcmplx(0.d0, 0.d0)
!
! - Orders: NUME_ORDRE (default: the last one), NUME_ORDRE_FIN (secant)
!
    call rsorac(result, 'LONUTI', 0_8, rbid, k8b, cbid, rbid, k8b, tord, 1_8, ibid)
    nbord = tord(1)
    allocate (ordr(max(nbord, 1)))
    call rsorac(result, 'TOUT_ORDRE', 0_8, rbid, k8b, cbid, rbid, k8b, ordr, nbord, ibid)
    iord = maxval(ordr(1:nbord))
    call getvis(' ', 'NUME_ORDRE', scal=iord, nbret=nbret)
    call getvis(' ', 'NUME_ORDRE_FIN', scal=iordf, nbret=nbret)
    secant = nbret .eq. 1
!
! - Cells
!
    call jeexin(jexnom(mesh//'.GROUPEMA', grma), iret)
    if (iret .eq. 0) call utmess('F', 'ERNST_2', sk=grma)
    call jelira(jexnom(mesh//'.GROUPEMA', grma), 'LONUTI', ncel)
    call jeveuo(jexnom(mesh//'.GROUPEMA', grma), 'L', vi=gma)
!
! - Sections (BARRE: CARGENBA A1; CABLE: CARCABLE SECT) and materials
!
    cesb = '&&OP0013.CARGENBA'
    cesc = '&&OP0013.CARCABLE'
    cesm = '&&OP0013.CHAMPMAT'
    iba = 0
    icb = 0
    call exisd('CARTE', carael//'.CARGENBA', iret)
    if (iret .ne. 0) then
        call carces(carael//'.CARGENBA', 'ELEM', ' ', 'V', cesb, 'A', iret)
        call jeveuo(cesb//'.CESD', 'L', jbd)
        call jeveuo(cesb//'.CESL', 'L', jbl)
        call jeveuo(cesb//'.CESC', 'L', vk8=cb)
        call jeveuo(cesb//'.CESV', 'L', vr=vb)
        iba = findloc(cb, 'A1      ', 1)
    end if
    call exisd('CARTE', carael//'.CARCABLE', iret)
    if (iret .ne. 0) then
        call carces(carael//'.CARCABLE', 'ELEM', ' ', 'V', cesc, 'A', iret)
        call jeveuo(cesc//'.CESD', 'L', jcd)
        call jeveuo(cesc//'.CESL', 'L', jcl)
        call jeveuo(cesc//'.CESC', 'L', vk8=cc)
        call jeveuo(cesc//'.CESV', 'L', vr=vc)
        icb = findloc(cc, 'SECT    ', 1)
    end if
    call carces(chmat//'.CHAMP_MAT', 'ELEM', ' ', 'V', cesm, 'A', iret)
    call jeveuo(cesm//'.CESD', 'L', jmd)
    call jeveuo(cesm//'.CESL', 'L', jml)
    call jeveuo(cesm//'.CESV', 'L', vk8=vmat)
    nomres(1) = 'E'
    nomres(2) = 'NU'
    nomres(3) = 'RHO'
    nomres(4) = 'ALPHA'
!
! - Cell data (type, section, material)
!
    allocate (cable(ncel), area(ncel), mat(4, ncel), cnod(2, ncel), lm(ncel))
    allocate (lc(2, ncel), lh(2, ncel), t(2, ncel))
    do icel = 1, ncel
        numa = gma(icel)
        nomma = int_to_char8(numa)
        nomte = ' '
        if (tyfe(numa) .gt. 0) call jenuno(jexnum('&CATA.TE.NOMTE', tyfe(numa)), nomte)
        if (nomte .ne. 'MECA_BARRE' .and. nomte .ne. 'MECA_2D_BARRE' .and. &
            nomte .ne. 'MECABL2') call utmess('F', 'ERNST_3', nk=2, valk=(/nomma, nomte(1:8)/))
        cable(icel) = nomte .eq. 'MECABL2'
        iad = 0
        if (cable(icel)) then
            if (icb .gt. 0) call cesexi('C', jcd, jcl, numa, 1_8, 1_8, icb, iad)
            if (iad .gt. 0) area(icel) = vc(iad)
        else
            if (iba .gt. 0) call cesexi('C', jbd, jbl, numa, 1_8, 1_8, iba, iad)
            if (iad .gt. 0) area(icel) = vb(iad)
        end if
        if (iad .le. 0) call utmess('F', 'ERNST_4', sk=nomma)
        if (area(icel) .le. 0.d0) call utmess('F', 'ERNST_4', sk=nomma)
        call cesexi('C', jmd, jml, numa, 1_8, 1_8, 1_8, iad)
        if (iad .le. 0) call utmess('F', 'ERNST_5', sk=nomma)
        nommat = vmat(iad)
        valres = 0.d0
        call rcvale(nommat, 'ELAS', 0_8, [k8b], [0.d0], 4_8, nomres, valres, icodre, 0_8)
        if (icodre(1) .ne. 0) call utmess('F', 'ERNST_5', sk=nomma)
        if (icodre(3) .ne. 0) call utmess('F', 'ERNST_6', nk=2, valk=(/nommat, nomma/))
        mat(:, icel) = valres
        call jeveuo(jexnum(mesh//'.CONNEX', numa), 'L', vi=cnx)
        cnod(:, icel) = cnx(1:2)
        lm(icel) = norm2(coor(3*(cnx(2)-1)+1:3*cnx(2))-coor(3*(cnx(1)-1)+1:3*cnx(1)))
    end do
    call detrsd('CHAM_ELEM_S', cesm)
    call exisd('CHAM_ELEM_S', cesb, iret)
    if (iret .ne. 0) call detrsd('CHAM_ELEM_S', cesb)
    call exisd('CHAM_ELEM_S', cesc, iret)
    if (iret .ne. 0) call detrsd('CHAM_ELEM_S', cesc)
!
! - Chord, horizontal projection and tension at each state
!
    call cell_states(iord, 1_8)
    if (secant) call cell_states(iordf, 2_8)
!
! - Moduli (horizontal projection of the first state for both) and table
!
    call tbcrsd(resu, 'G')
    if (secant) then
        call tbajpa(resu, nbpara, nompar, typpar)
    else
        call tbajpa(resu, 10_8, nompar(1:10), typpar(1:10))
    end if
    nalarm = 0
    do icel = 1, ncel
        numa = gma(icel)
        e = mat(1, icel)
        gam = mat(3, icel)*grav
        sig = t(:, icel)/area(icel)
        chi = gam*area(icel)*lh(1, icel)/t(1, icel)
        et = e/(1.d0+(gam*lh(1, icel))**2*e/(12.d0*sig(1)**3))
        if (chi .gt. chimax) then
            nalarm = nalarm+1
            if (nalarm .le. 10) call utmess('A', 'ERNST_8', sk=int_to_char8(numa), nr=2, &
                                            valr=(/chi, chimax/))
        end if
        vint(1) = numa
        vreal(1) = lc(1, icel)
        vreal(2) = lh(1, icel)
        vreal(3) = t(1, icel)
        vreal(4) = chi
        vreal(5:8) = mat(:, icel)
        vreal(9) = et
        if (secant) then
            es = e/(1.d0+(gam*lh(1, icel))**2*(sig(1)+sig(2))*e/(24.d0*sig(1)**2*sig(2)**2))
            vint(2) = iordf
            vreal(10) = t(2, icel)
            vreal(11) = es
            call tbajli(resu, nbpara, nompar, vint, vreal, [cbid], [k8b], 0_8)
        else
            call tbajli(resu, 10_8, nompar(1:10), vint(1:1), vreal(1:9), [cbid], [k8b], 0_8)
        end if
    end do
!
contains
!
! Chord lc, horizontal projection lh and tension t of every cell at order io.
    subroutine cell_states(io, ist)
        integer(kind=8), intent(in) :: io, ist
        character(len=19) :: cham, ces, cns
        integer(kind=8) :: ier, jsd, jsl, isn, idp(3), kk, jj, n, ic, iad2
        real(kind=8) :: x(3, 2), dd(3)
        real(kind=8), pointer :: sv(:) => null(), nv(:) => null()
        character(len=8), pointer :: sc(:) => null(), nc(:) => null()
        aster_logical, pointer :: nl(:) => null()
!
        ces = '&&OP0013.SIEF'
        cns = '&&OP0013.DEPL'
        if (geom .eq. 'DEFORMEE') then
            call rsexch(' ', result, 'DEPL', io, cham, ier)
            if (ier .ne. 0) call utmess('F', 'ERNST_7', nk=2, valk=(/result, 'DEPL    '/), &
                                        si=io)
            call cnocns(cham, 'V', cns)
            call jeveuo(cns//'.CNSC', 'L', vk8=nc)
            call jeveuo(cns//'.CNSV', 'L', vr=nv)
            call jeveuo(cns//'.CNSL', 'L', vl=nl)
            call jelira(cns//'.CNSC', 'LONMAX', n)
            do kk = 1, 3
                idp(kk) = findloc(nc, ndepl(kk), 1)
            end do
        end if
        call rsexch(' ', result, 'SIEF_ELGA', io, cham, ier)
        if (ier .ne. 0) call utmess('F', 'ERNST_7', nk=2, valk=(/result, 'SIEF_ELGA'/), si=io)
        call celces(cham, 'V', ces)
        call jeveuo(ces//'.CESD', 'L', jsd)
        call jeveuo(ces//'.CESL', 'L', jsl)
        call jeveuo(ces//'.CESC', 'L', vk8=sc)
        call jeveuo(ces//'.CESV', 'L', vr=sv)
        isn = findloc(sc, 'N       ', 1)
!
        do ic = 1, ncel
            do kk = 1, 2
                x(:, kk) = coor(3*(cnod(kk, ic)-1)+1:3*cnod(kk, ic))
                if (geom .ne. 'DEFORMEE') cycle
                do jj = 1, 3
                    if (idp(jj) .eq. 0) cycle
                    iad2 = (cnod(kk, ic)-1)*n+idp(jj)
                    if (nl(iad2)) x(jj, kk) = x(jj, kk)+nv(iad2)
                end do
            end do
            dd = x(:, 2)-x(:, 1)
            lc(ist, ic) = norm2(dd)
            lh(ist, ic) = norm2(dd-dot_product(dd, dirg)*dirg)
            iad2 = 0
            if (isn .gt. 0) call cesexi('C', jsd, jsl, gma(ic), 1_8, 1_8, isn, iad2)
            if (iad2 .le. 0) call utmess('F', 'ERNST_7', nk=2, &
                                         valk=(/result, 'SIEF_ELGA'/), si=io)
            t(ist, ic) = sv(iad2)
            if (cable(ic)) t(ist, ic) = t(ist, ic)*lc(ist, ic)/lm(ic)
            if (t(ist, ic) .le. 0.d0) call utmess('F', 'ERNST_9', sk=int_to_char8(gma(ic)), &
                                                  si=io, sr=t(ist, ic))
        end do
        call detrsd('CHAM_ELEM_S', ces)
        if (geom .eq. 'DEFORMEE') call detrsd('CHAM_NO_S', cns)
    end subroutine cell_states
!
end subroutine op0013
