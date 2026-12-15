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
module pco_aster_module
! ----------------------------------------------------------------------
!
!     Data of the curved beam elements POU_COURBE of a model, outside the
!     elementary computations: geometry of the SEG3 cell, orientation
!     (GAMMA of CARA_ELEM), section (CARA_ELEM POUTRE, variable sections
!     included) and elastic material (CHAM_MATER, ELAS E, NU, RHO), the
!     same values as te0059 reads; the loads applied inside these elements
!     by an analysis (FORCE_POUTRE, PESANTEUR, PRE_EPSI, thermal strain),
!     read from its result for POST_BARRE.
!
! ----------------------------------------------------------------------
    use poutre_courbe_module, only: pco_elem, pco_init, pco_load, pco_add_func, pco_add_seg
    use listLoad_module, only: getNbLoadsFromList
    implicit none
    private
#include "asterf_types.h"
#include "jeveux.h"
#include "asterfort/carces.h"
#include "asterfort/cesexi.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/exisd.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jenuno.h"
#include "asterfort/jelira.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnum.h"
#include "asterfort/rcvale.h"
#include "asterfort/utmess.h"
#include "asterfort/celces.h"
#include "asterfort/fointe.h"
#include "asterfort/jeexin.h"
#include "asterfort/rs_get_listload.h"
#include "asterfort/rsadpa.h"
#include "asterfort/rsexpa.h"
#include "asterfort/vrcins.h"
#include "asterfort/vrcref.h"
    public :: pco_cells, pco_curved, pco_analysis_loads
!
contains
!
! For the cells cells(1:nc) of the mesh of the model, all MECA_POU_COURBE
! elements: element data els(1:nc) (geometry and section only when chmat is
! blank).
    subroutine pco_cells(model, carael, chmat, nc, cells, els)
        character(len=8), intent(in) :: model, carael, chmat
        integer(kind=8), intent(in) :: nc, cells(nc)
        type(pco_elem), intent(out) :: els(nc)
!
        integer(kind=8), parameter :: ncar = 17, ngeo = 13
        character(len=8), parameter :: ncarac(ncar) = (/'A1      ', 'IY1     ', 'IZ1     ', &
                                                        'AY1     ', 'AZ1     ', 'EY1     ', &
                                                        'EZ1     ', 'JX1     ', 'A2      ', &
                                                        'IY2     ', 'IZ2     ', 'AY2     ', &
                                                        'AZ2     ', 'EY2     ', 'EZ2     ', &
                                                        'JX2     ', 'TVAR    '/)
        character(len=8), parameter :: ngeom(ngeo) = (/'HY1     ', 'HZ1     ', 'EPY1    ', &
                                                       'EPZ1    ', 'HY2     ', 'HZ2     ', &
                                                       'EPY2    ', 'EPZ2    ', 'R1      ', &
                                                       'EP1     ', 'R2      ', 'EP2     ', &
                                                       'TSEC    '/)
        character(len=19) :: ligrel, cesc, ceso, cesm, cesg
        character(len=8) :: mesh, nommat, k8b, nomma, nomte8
        character(len=16) :: nomte, nomres(2)
        integer(kind=8) :: ic, numa, k, iad, iret, jcd, jcl, jod, jol, jmd, jml, jgd, jgl
        integer(kind=8) :: icm(ncar), ico, icg(ngeo), icodre(2), ier
        real(kind=8) :: car(ncar), geo(ngeo), orie(3), valres(2), vopt(1), xyz(3, 3)
        aster_logical :: lgeo
        integer(kind=8), pointer :: tyfe(:) => null(), cnx(:) => null()
        real(kind=8), pointer :: coor(:) => null(), vcar(:) => null(), vori(:) => null()
        real(kind=8), pointer :: vgeo(:) => null()
        character(len=8), pointer :: ccar(:) => null(), cori(:) => null(), vmat(:) => null()
        character(len=8), pointer :: cgeo(:) => null()
!
        call dismoi('NOM_LIGREL', model, 'MODELE', repk=ligrel)
        call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
        call jeveuo(ligrel//'.TYFE', 'L', vi=tyfe)
        call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
!
        cesc = '&&PCOASTER.CARGENPO'
        ceso = '&&PCOASTER.CARORIEN'
        cesm = '&&PCOASTER.CHAMPMAT'
        cesg = '&&PCOASTER.CARGEOPO'
        call carces(carael//'.CARGENPO', 'ELEM', ' ', 'V', cesc, 'A', iret)
        call carces(carael//'.CARORIEN', 'ELEM', ' ', 'V', ceso, 'A', iret)
        if (chmat .ne. ' ') call carces(chmat//'.CHAMP_MAT', 'ELEM', ' ', 'V', cesm, 'A', iret)
        call exisd('CARTE', carael//'.CARGEOPO', iret)
        lgeo = iret .ne. 0
        if (lgeo) call carces(carael//'.CARGEOPO', 'ELEM', ' ', 'V', cesg, 'A', iret)
        call jeveuo(cesc//'.CESD', 'L', jcd)
        call jeveuo(cesc//'.CESL', 'L', jcl)
        call jeveuo(cesc//'.CESC', 'L', vk8=ccar)
        call jeveuo(cesc//'.CESV', 'L', vr=vcar)
        call jeveuo(ceso//'.CESD', 'L', jod)
        call jeveuo(ceso//'.CESL', 'L', jol)
        call jeveuo(ceso//'.CESC', 'L', vk8=cori)
        call jeveuo(ceso//'.CESV', 'L', vr=vori)
        if (chmat .ne. ' ') then
            call jeveuo(cesm//'.CESD', 'L', jmd)
            call jeveuo(cesm//'.CESL', 'L', jml)
            call jeveuo(cesm//'.CESV', 'L', vk8=vmat)
        end if
        icm = 0
        do k = 1, ncar
            do ic = 1, size(ccar)
                if (ccar(ic) .eq. ncarac(k)) icm(k) = ic
            end do
        end do
        ico = 0
        do ic = 1, size(cori)
            if (cori(ic) .eq. 'GAMMA') ico = ic
        end do
        icg = 0
        if (lgeo) then
            call jeveuo(cesg//'.CESD', 'L', jgd)
            call jeveuo(cesg//'.CESL', 'L', jgl)
            call jeveuo(cesg//'.CESC', 'L', vk8=cgeo)
            call jeveuo(cesg//'.CESV', 'L', vr=vgeo)
            do k = 1, ngeo
                do ic = 1, size(cgeo)
                    if (cgeo(ic) .eq. ngeom(k)) icg(k) = ic
                end do
            end do
        end if
        nomres(1) = 'E'
        nomres(2) = 'NU'
        k8b = ' '
!
        do ic = 1, nc
            numa = cells(ic)
            nomma = int_to_char8(numa)
            nomte = ' '
            if (tyfe(numa) .gt. 0) call jenuno(jexnum('&CATA.TE.NOMTE', tyfe(numa)), nomte)
            if (nomte .ne. 'MECA_POU_COURBE') then
                nomte8 = nomte(1:8)
                call utmess('F', 'POUTRECOURBE_7', nk=2, valk=(/nomma, nomte8/))
            end if
! geometry and orientation
            call jeveuo(jexnum(mesh//'.CONNEX', numa), 'L', vi=cnx)
            do k = 1, 3
                xyz(:, k) = coor(3*(cnx(k)-1)+1:3*(cnx(k)-1)+3)
            end do
            orie = 0.d0
            if (ico .gt. 0) then
                call cesexi('C', jod, jol, numa, 1_8, 1_8, ico, iad)
                if (iad .gt. 0) orie(3) = vori(iad)
            end if
            call pco_init(xyz, orie, els(ic), ier)
            if (ier .ne. 0) call utmess('F', 'POUTRECOURBE_1', sk=nomma)
! section (values of AFFE_CARA_ELEM, as te0059)
            car = 0.d0
            do k = 1, ncar
                if (icm(k) .eq. 0) cycle
                call cesexi('C', jcd, jcl, numa, 1_8, 1_8, icm(k), iad)
                if (iad .gt. 0) car(k) = vcar(iad)
            end do
            els(ic)%sec1 = car(1:8)
            els(ic)%sec2 = car(9:16)
            els(ic)%tvar = nint(car(17))
            if (els(ic)%tvar .ne. 0 .and. lgeo) then
                geo = 0.d0
                do k = 1, ngeo
                    if (icg(k) .eq. 0) cycle
                    call cesexi('C', jgd, jgl, numa, 1_8, 1_8, icg(k), iad)
                    if (iad .gt. 0) geo(k) = vgeo(iad)
                end do
                els(ic)%tsec = nint(geo(13))
                if (els(ic)%tsec .eq. 1) then
                    els(ic)%geo1 = geo(1:4)
                    els(ic)%geo2 = geo(5:8)
                else if (els(ic)%tsec .eq. 2) then
                    els(ic)%geo1(1:2) = geo(9:10)
                    els(ic)%geo2(1:2) = geo(11:12)
                end if
            end if
! material
            if (chmat .eq. ' ') cycle
            call cesexi('C', jmd, jml, numa, 1_8, 1_8, 1_8, iad)
            if (iad .le. 0) call utmess('F', 'POUTRECOURBE_8', sk=nomma)
            nommat = vmat(iad)
            call rcvale(nommat, 'ELAS', 0_8, [k8b], [0.d0], 2_8, nomres, valres, icodre, 1_8)
            els(ic)%young = valres(1)
            els(ic)%shear = valres(1)/(2.d0*(1.d0+valres(2)))
            call rcvale(nommat, 'ELAS', 0_8, [k8b], [0.d0], 1_8, ['RHO     '], vopt, icodre, 0_8)
            els(ic)%rho = 0.d0
            if (icodre(1) .eq. 0) els(ic)%rho = vopt(1)
        end do
!
        call detrsd('CHAM_ELEM_S', cesc)
        call detrsd('CHAM_ELEM_S', ceso)
        if (chmat .ne. ' ') call detrsd('CHAM_ELEM_S', cesm)
        if (lgeo) call detrsd('CHAM_ELEM_S', cesg)
    end subroutine pco_cells

! True for the cells carrying a MECA_POU_COURBE element of the model.
    subroutine pco_curved(model, nc, cells, lcur)
        character(len=8), intent(in) :: model
        integer(kind=8), intent(in) :: nc, cells(nc)
        aster_logical, intent(out) :: lcur(nc)
        character(len=19) :: ligrel
        character(len=16) :: nomte
        integer(kind=8) :: ic
        integer(kind=8), pointer :: tyfe(:) => null()
        call dismoi('NOM_LIGREL', model, 'MODELE', repk=ligrel)
        call jeveuo(ligrel//'.TYFE', 'L', vi=tyfe)
        do ic = 1, nc
            nomte = ' '
            if (tyfe(cells(ic)) .gt. 0) call jenuno(jexnum('&CATA.TE.NOMTE', tyfe(cells(ic))), &
                                                    nomte)
            lcur(ic) = nomte .eq. 'MECA_POU_COURBE'
        end do
    end subroutine pco_curved
!
! Loads applied inside the POU_COURBE elements els(1:nc) (cells cells(1:nc))
! by the analysis at the order iord of result, as te0059 applies them, each
! with the value at INST of its multiplier function: lds(ic) (FORCE_POUTRE
! real global summed, real local as segments of the arc, functions as a list;
! PESANTEUR as an acceleration), e0(:, ic) the uniform imposed strain (PRE_EPSI
! real, mean thermal strain of the cell), and PRE_EPSI by functions: at most
! one load per cell, names fnam(:, ic) (blank if none) and multiplier fco(ic).
! inst: instant of the order (0 if the result has none).
    subroutine pco_analysis_loads(result, iord, model, chmat, carael, nc, cells, els, lds, &
                                  e0, fnam, fco, inst)
        character(len=8), intent(in) :: result, model, chmat, carael
        integer(kind=8), intent(in) :: iord, nc, cells(nc)
        type(pco_elem), intent(in) :: els(nc)
        type(pco_load), intent(inout) :: lds(nc)
        real(kind=8), intent(out) :: e0(6, nc), fco(nc), inst
        character(len=8), intent(out) :: fnam(3, nc)
!
        character(len=8), parameter :: nf(7) = (/'FX      ', 'FY      ', 'FZ      ', &
                                                 'MX      ', 'MY      ', 'MZ      ', &
                                                 'REP     '/)
        character(len=8), parameter :: npe(4) = (/'G       ', 'AG      ', 'BG      ', &
                                                  'CG      '/)
        character(len=8), parameter :: nep(6) = (/'EPX     ', 'KY      ', 'KZ      ', &
                                                  'VECT_2_X', 'VECT_2_Y', 'VECT_2_Z'/)
        character(len=19) :: llist, carte, cesf, cvar, cref, csv, csr, cesm
        character(len=8) :: charge, gd, k8b, nommat, names(6)
        character(len=24) :: nomfct
        character(len=2) :: codret
        integer(kind=8) :: iexcit, nbchar, ich, iret, ier, ic, numa, k, jfd, jfl, iad, jinst
        integer(kind=8) :: icf(7), jvd, jvl, jrd, jrl, itemp, nbcvrc, npt, ipt, nt, iad2
        integer(kind=8) :: jmd, jml, icodre(1)
        real(kind=8) :: fmul, q(6), v(6), tm, trm, rep, alpha(1)
        aster_logical :: lloc, lset
        real(kind=8), pointer :: fv(:) => null(), vv(:) => null(), vr(:) => null()
        character(len=8), pointer :: fk(:) => null(), fc(:) => null(), vmat(:) => null()
        character(len=8), pointer :: cvarc(:) => null(), cvcmp(:) => null()
        character(len=24), pointer :: lname(:) => null(), lfunc(:) => null()
!
        e0 = 0.d0
        fco = 0.d0
        fnam = ' '
        k8b = ' '
        inst = 0.d0
        call rsexpa(result, 0_8, 'INST', iret)
        if (iret .ne. 0) then
            call rsadpa(result, 'L', 1_8, 'INST', iord, 0_8, sjv=jinst, styp=k8b)
            inst = zr(jinst)
        end if
        do ic = 1, nc
            lds(ic)%inst = inst
        end do
!
! - Loads of the order
        llist = ' '
        call rs_get_listload(result, iord, llist, iexcit)
        nbchar = 0
        if (llist .ne. ' ') call getNbLoadsFromList(llist, nbchar)
        if (nbchar .gt. 0) then
            call jeveuo(llist//'.LCHA', 'L', vk24=lname)
            call jeveuo(llist//'.FCHA', 'L', vk24=lfunc)
        end if
        cesf = '&&PCOASTER.CHARGE'
        do ich = 1, nbchar
            charge = lname(ich) (1:8)
            nomfct = lfunc(ich)
            fmul = 1.d0
            if (nomfct .ne. ' ') call fointe('F', nomfct, 1_8, ['INST'], [inst], fmul, ier)
! FORCE_POUTRE
            carte = charge//'.CHME.F1D1D'
            call jeexin(carte//'.DESC', iret)
            if (iret .ne. 0) then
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
                do ic = 1, nc
                    numa = cells(ic)
                    if (gd .eq. 'FORC_R') then
                        q = 0.d0
                        lset = .false.
                        do k = 1, 6
                            if (icf(k) .eq. 0) cycle
                            call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(k), iad)
                            if (iad .gt. 0) then
                                q(k) = fmul*fv(iad)
                                lset = .true.
                            end if
                        end do
                        if (.not. lset .or. all(q .eq. 0.d0)) cycle
                        rep = 0.d0
                        if (icf(7) .gt. 0) then
                            call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(7), iad)
                            if (iad .gt. 0) rep = abs(fv(iad))
                        end if
                        if (rep .gt. 1.001d0) call utmess('F', 'POUTRECOURBE_12', &
                                                          sk=int_to_char8(numa), si=iord)
                        if (rep .ge. 1.d-3) then
! local axes of the arc: uniform distributed loads of the components
                            do k = 1, 6
                                if (q(k) .ne. 0.d0) call pco_add_seg(lds(ic), k, 0.d0, &
                                                                     els(ic)%leng, &
                                                                     (/q(k), q(k), q(k)/))
                            end do
                        else
                            lds(ic)%lreal = .true.
                            lds(ic)%q = lds(ic)%q+q
                        end if
                    else
                        if (icf(1) .eq. 0) cycle
                        call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(1), iad)
                        if (iad .le. 0) cycle
                        names = ' '
                        do k = 1, 6
                            if (icf(k) .eq. 0) cycle
                            call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(k), iad)
                            if (iad .gt. 0) names(k) = fk(iad)
                        end do
                        lloc = .false.
                        if (icf(7) .gt. 0) then
                            call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(7), iad)
                            if (iad .gt. 0) then
                                if (fk(iad) .eq. 'VENT') call utmess('F', 'POUTRECOURBE_12', &
                                                                     sk=int_to_char8(numa), &
                                                                     si=iord)
                                lloc = fk(iad) .eq. 'LOCAL'
                            end if
                        end if
                        call pco_add_func(lds(ic), names, fmul, lloc)
                    end if
                end do
                call detrsd('CHAM_ELEM_S', cesf)
            end if
! PESANTEUR
            carte = charge//'.CHME.PESAN'
            call jeexin(carte//'.DESC', iret)
            if (iret .ne. 0) then
                call carces(carte, 'ELEM', ' ', 'V', cesf, 'A', iret)
                call jeveuo(cesf//'.CESD', 'L', jfd)
                call jeveuo(cesf//'.CESL', 'L', jfl)
                call jeveuo(cesf//'.CESC', 'L', vk8=fc)
                call jeveuo(cesf//'.CESV', 'L', vr=fv)
                do k = 1, 4
                    icf(k) = findloc(fc, npe(k), 1)
                end do
                do ic = 1, nc
                    v = 0.d0
                    do k = 1, 4
                        if (icf(k) .eq. 0) cycle
                        call cesexi('C', jfd, jfl, cells(ic), 1_8, 1_8, icf(k), iad)
                        if (iad .gt. 0) v(k) = fv(iad)
                    end do
                    if (v(1) .eq. 0.d0) cycle
                    lds(ic)%lgrav = .true.
                    lds(ic)%grav = lds(ic)%grav+fmul*v(1)*v(2:4)
                end do
                call detrsd('CHAM_ELEM_S', cesf)
            end if
! PRE_EPSI
            carte = charge//'.CHME.EPSIN'
            call jeexin(carte//'.DESC', iret)
            if (iret .ne. 0) then
                call dismoi('NOM_GD', carte, 'CARTE', repk=gd)
                call carces(carte, 'ELEM', ' ', 'V', cesf, 'A', iret)
                call jeveuo(cesf//'.CESD', 'L', jfd)
                call jeveuo(cesf//'.CESL', 'L', jfl)
                call jeveuo(cesf//'.CESC', 'L', vk8=fc)
                do k = 1, 6
                    icf(k) = findloc(fc, nep(k), 1)
                end do
                if (gd .eq. 'EPSI_R') then
                    call jeveuo(cesf//'.CESV', 'L', vr=fv)
                else
                    call jeveuo(cesf//'.CESV', 'L', vk8=fk)
                end if
                do ic = 1, nc
                    numa = cells(ic)
                    if (icf(1) .eq. 0) cycle
                    call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(1), iad)
                    if (iad .le. 0) cycle
                    if (gd .eq. 'EPSI_R') then
                        v = 0.d0
                        do k = 1, 6
                            if (icf(k) .eq. 0) cycle
                            call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(k), iad)
                            if (iad .gt. 0) v(k) = fv(iad)
                        end do
                        if (any(v(4:6) .ne. 0.d0)) call utmess('F', 'POUTRECOURBE_4', &
                                                               sk=int_to_char8(numa))
                        e0(1, ic) = e0(1, ic)+fmul*v(1)
                        e0(5, ic) = e0(5, ic)+fmul*v(2)
                        e0(6, ic) = e0(6, ic)+fmul*v(3)
                    else
                        if (fnam(1, ic) .ne. ' ') call utmess('F', 'POUTRECOURBE_11', &
                                                              sk=int_to_char8(numa), si=iord)
                        do k = 1, 3
                            call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(k), iad)
                            fnam(k, ic) = fk(iad)
                        end do
                        do k = 4, 6
                            if (icf(k) .eq. 0) cycle
                            call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(k), iad)
                            if (iad .le. 0) cycle
                            call fointe('F', fk(iad), 0_8, [' '], [0.d0], v(k), ier)
                            if (v(k) .ne. 0.d0) call utmess('F', 'POUTRECOURBE_4', &
                                                            sk=int_to_char8(numa))
                        end do
                        fco(ic) = fmul
                    end if
                end do
                call detrsd('CHAM_ELEM_S', cesf)
            end if
        end do
!
! - Thermal strain (mean of the cell, as te0059 by verifm)
        call jeexin(chmat//'.CVRCVARC', iret)
        if (iret .eq. 0) return
        call jeveuo(chmat//'.CVRCVARC', 'L', vk8=cvarc)
        call jeveuo(chmat//'.CVRCCMP', 'L', vk8=cvcmp)
        call jelira(chmat//'.CVRCVARC', 'LONMAX', nbcvrc)
        itemp = 0
        do k = 1, nbcvrc
            if (cvarc(k) .eq. 'TEMP' .and. cvcmp(k) .eq. 'TEMP') itemp = k
        end do
        if (itemp .eq. 0) return
        cvar = '&&PCOASTER.VARC'
        cref = '&&PCOASTER.VREF'
        csv = '&&PCOASTER.VARCS'
        csr = '&&PCOASTER.VREFS'
        cesm = '&&PCOASTER.CHAMPMAT'
        call vrcins(model, chmat, carael, inst, cvar, codret)
        call vrcref(model, chmat, carael, cref)
        call celces(cvar, 'V', csv)
        call celces(cref, 'V', csr)
        call carces(chmat//'.CHAMP_MAT', 'ELEM', ' ', 'V', cesm, 'A', iret)
        call jeveuo(cesm//'.CESD', 'L', jmd)
        call jeveuo(cesm//'.CESL', 'L', jml)
        call jeveuo(cesm//'.CESV', 'L', vk8=vmat)
        call jeveuo(csv//'.CESD', 'L', jvd)
        call jeveuo(csv//'.CESL', 'L', jvl)
        call jeveuo(csv//'.CESV', 'L', vr=vv)
        call jeveuo(csr//'.CESD', 'L', jrd)
        call jeveuo(csr//'.CESL', 'L', jrl)
        call jeveuo(csr//'.CESV', 'L', vr=vr)
        do ic = 1, nc
            numa = cells(ic)
            npt = zi(jvd-1+5+4*(numa-1)+1)
            tm = 0.d0
            trm = 0.d0
            nt = 0
            do ipt = 1, npt
                call cesexi('C', jvd, jvl, numa, ipt, 1_8, itemp, iad)
                call cesexi('C', jrd, jrl, numa, ipt, 1_8, itemp, iad2)
                if (iad .le. 0 .or. iad2 .le. 0) cycle
! undefined values are NaN
                if (vv(iad) .ne. vv(iad) .or. vr(iad2) .ne. vr(iad2)) cycle
                tm = tm+vv(iad)
                trm = trm+vr(iad2)
                nt = nt+1
            end do
            if (nt .eq. 0) cycle
            call cesexi('C', jmd, jml, numa, 1_8, 1_8, 1_8, iad)
            if (iad .le. 0) cycle
            nommat = vmat(iad)
            call rcvale(nommat, 'ELAS', 0_8, [k8b], [0.d0], 1_8, ['ALPHA   '], alpha, icodre, &
                        0_8)
            if (icodre(1) .ne. 0) cycle
            e0(1, ic) = e0(1, ic)+alpha(1)*(tm-trm)/dble(nt)
        end do
        call detrsd('CHAM_ELEM', cvar)
        call detrsd('CHAM_ELEM', cref)
        call detrsd('CHAM_ELEM_S', csv)
        call detrsd('CHAM_ELEM_S', csr)
        call detrsd('CHAM_ELEM_S', cesm)
    end subroutine pco_analysis_loads
!
end module pco_aster_module
