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
subroutine te0059(option, nomte)
!
    use Behaviour_module, only: behaviourOption
    use poutre_courbe_module, only: pco_elem, pco_load, pco_init, pco_rigi, pco_loadvec, &
                                    pco_state, pco_mass, pco_compl, pco_point
    implicit none
#include "jeveux.h"
#include "asterf_types.h"
#include "asterfort/assert.h"
#include "asterfort/elrefe_info.h"
#include "asterfort/fointe.h"
#include "asterfort/jevech.h"
#include "asterfort/poutre_modloc.h"
#include "asterfort/rcvalb.h"
#include "asterfort/tecach.h"
#include "asterfort/tecael.h"
#include "asterfort/utmess.h"
#include "asterfort/verifm.h"
#include "asterfort/Behaviour_type.h"
    character(len=16), intent(in) :: option, nomte
!
! --------------------------------------------------------------------------------------------------
!
! Element: MECA_POU_COURBE (modelisation POU_COURBE), beam on a circular arc
! (cell SEG3, the middle node without degree of freedom), flexibility method
! with exact integrals (poutre_courbe_module).
!
! Options:
!   RIGI_MECA, MASS_MECA, MASS_MECA_DIAG, MASS_MECA_EXPLI, M_GAMMA, MASS_INER
!   CHAR_MECA_PESA_R, CHAR_MECA_FR1D1D, CHAR_MECA_FF1D1D (TYPE_CHARGE = 'FORCE',
!   REP = 'GLOBAL' or 'LOCAL'), CHAR_MECA_TEMP_R, CHAR_MECA_EPSI_R/F
!   RIGI_MECA_TANG, RAPH_MECA, FULL_MECA (RELATION = 'ELAS', DEFORMATION =
!   'PETIT': the element is linear elastic)
!   FORC_NODA, SIEF_ELGA, EFGE_ELNO, DEGE_ELNO, REPERE_LOCAL
!
! Internal forces: exact, those of the element at the arc abscissa s (positive
! face, code_aster's sign convention). SIEF_ELGA at the points of arc abscissa
! (1 + xi) L / 2, xi the Gauss points of the family RIGI, comes from the
! displacements and the temperature; FORC_NODA from SIEF_ELGA (the unloaded
! state of the element is S(s) = J(s) p2); EFGE_ELNO at nodes 1, 2, 3
! adds the exact effect of the distributed loads given to CALC_CHAMP and the
! distributed inertia of a dynamic result.
!
! --------------------------------------------------------------------------------------------------
!
    type(pco_elem) :: el
    type(pco_load) :: ld, ld0
    integer(kind=8), parameter :: nbcar = 17
    character(len=8), parameter :: nomcar(nbcar) = (/'A1  ', 'IY1 ', 'IZ1 ', 'AY1 ', 'AZ1 ', &
                                                     'EY1 ', 'EZ1 ', 'JX1 ', 'A2  ', 'IY2 ', &
                                                     'IZ2 ', 'AY2 ', 'AZ2 ', 'EY2 ', 'EZ2 ', &
                                                     'JX2 ', 'TVAR'/)
    integer(kind=8), parameter :: nbgeo = 13
    character(len=8), parameter :: nomgeo(nbgeo) = (/'HY1 ', 'HZ1 ', 'EPY1', 'EPZ1', 'HY2 ', &
                                                     'HZ2 ', 'EPY2', 'EPZ2', 'R1  ', 'EP1 ', &
                                                     'R2  ', 'EP2 ', 'TSEC'/)
    real(kind=8) :: geo(nbgeo)
    real(kind=8) :: car(nbcar), xyz(3, 3), orie(3), valres(3), k22(6, 6), g(12, 6)
    real(kind=8) :: kel(12, 12), mel(12, 12), d(12), f(12), fth(12), e0(6), p2(6), sl(6, 3)
    real(kind=8) :: sv(3), mtot, xm(3), xi(3, 3), ri(3, 3), ig(3, 3), xg(3), epsth
    real(kind=8) :: cl(6, 6), vn(3), xmid(3)
    character(len=8) :: fnam(3)
    integer(kind=8) :: icodre(3), igeom, iorie, imate, ier, i, imat, ivect, idepl, idepm
    integer(kind=8) :: icont, ivari, icoret, iret, ipesa, iforc, itemps, iacce, idefi, ieff
    integer(kind=8) :: npg, jcoopg, kp, codret, iloc, irep, iadzi, iazk24
    aster_logical :: lMatr, lVect, lSigm, lVari
    character(len=16) :: rela_comp, defo_comp, suropt
    character(len=16), pointer :: compor(:) => null()
!
! --------------------------------------------------------------------------------------------------
!
! - Geometry and axes
!
    call jevech('PGEOMER', 'L', igeom)
    do i = 1, 3
        xyz(:, i) = zr(igeom+3*(i-1):igeom+3*i-1)
    end do
    orie = 0.d0
    call tecach('NNO', 'PCAORIE', 'L', iret, iad=iorie)
    if (iret .eq. 0) orie = zr(iorie:iorie+2)
    call pco_init(xyz, orie, el, ier)
    if (ier .ne. 0) then
        call tecael(iadzi, iazk24)
        call utmess('F', 'POUTRECOURBE_1', sk=zk24(iazk24-1+3) (1:8))
    end if
!
    if (option .eq. 'REPERE_LOCAL') then
        call jevech('PREPLO1', 'E', i)
        zr(i:i+2) = el%lamc(:, 1)
        call jevech('PREPLO2', 'E', i)
        zr(i:i+2) = el%lamc(:, 2)
        call jevech('PREPLO3', 'E', i)
        zr(i:i+2) = el%lamc(:, 3)
        goto 999
    end if
!
! - Material and section
!
    call jevech('PMATERC', 'L', imate)
    call rcvalb('FPG1', 1, 1, '+', zi(imate), ' ', 'ELAS', 0, ' ', [0.d0], &
                2, ['E ', 'NU'], valres, icodre, 1)
    call rcvalb('FPG1', 1, 1, '+', zi(imate), ' ', 'ELAS', 0, ' ', [0.d0], &
                1, ['RHO'], valres(3), icodre(3), 0)
    if (icodre(3) .ne. 0) valres(3) = 0.d0
    el%young = valres(1)
    el%shear = valres(1)/(2.d0*(1.d0+valres(2)))
    el%rho = valres(3)
    call poutre_modloc('CAGNPO', nomcar, nbcar, lvaleur=car)
    el%sec1 = car(1:8)
    el%sec2 = car(9:16)
!   poutre_modloc changes the sign of EY, EZ: back to the values of AFFE_CARA_ELEM
    el%sec1(6:7) = -el%sec1(6:7)
    el%sec2(6:7) = -el%sec2(6:7)
    el%tvar = nint(car(17))
    if (el%tvar .ne. 0) then
        call poutre_modloc('CAGEPO', nomgeo, nbgeo, lvaleur=geo)
        el%tsec = nint(geo(13))
        if (el%tsec .eq. 1) then
            el%geo1 = geo(1:4)
            el%geo2 = geo(5:8)
        else if (el%tsec .eq. 2) then
            el%geo1(1:2) = geo(9:10)
            el%geo2(1:2) = geo(11:12)
        end if
    end if
    call pco_rigi(el, k22, g, kel, ier)
    if (ier .ne. 0) then
        call tecael(iadzi, iazk24)
        call utmess('F', 'POUTRECOURBE_2', sk=zk24(iazk24-1+3) (1:8))
    end if
    e0 = 0.d0
!
! - Gauss points of the family RIGI: arc abscissae
!
    call elrefe_info(fami='RIGI', npg=npg, jcoopg=jcoopg)
    ASSERT(npg .le. 3)
    do kp = 1, npg
        sv(kp) = 0.5d0*(1.d0+zr(jcoopg+kp-1))*el%leng
    end do
!
    select case (option)
!
    case ('RIGI_MECA')
        call store_sym(kel)
!
    case ('MASS_MECA', 'MASS_MECA_DIAG', 'MASS_MECA_EXPLI', 'M_GAMMA', 'MASS_INER')
        if (el%rho .eq. 0.d0 .and. option .ne. 'MASS_INER') then
            call tecael(iadzi, iazk24)
            call utmess('F', 'POUTRECOURBE_3', sk=zk24(iazk24-1+3) (1:8))
        end if
        call pco_mass(el, k22, g, mel, mtot, xm, xi, ri)
        if (option .eq. 'MASS_MECA') then
            call store_sym(mel)
        else if (option .eq. 'M_GAMMA') then
            call jevech('PACCELR', 'L', iacce)
            call jevech('PVECTUR', 'E', ivect)
            zr(ivect:ivect+11) = matmul(mel, zr(iacce:iacce+11))
        else if (option .eq. 'MASS_INER') then
            call jevech('PMASSINE', 'E', imat)
            xg = 0.d0
            if (mtot .gt. 0.d0) xg = xm/mtot
!           inertia tensor about the centre of gravity
            ig = -xi+mtot*spread(xg, 2, 3)*spread(xg, 1, 3)+ri
            do i = 1, 3
                ig(i, i) = ig(i, i)+(xi(1, 1)+xi(2, 2)+xi(3, 3))-mtot*dot_product(xg, xg)
            end do
            zr(imat) = mtot
            zr(imat+1:imat+3) = xg
            zr(imat+4) = ig(1, 1)
            zr(imat+5) = ig(2, 2)
            zr(imat+6) = ig(3, 3)
            zr(imat+7) = ig(1, 2)
            zr(imat+8) = ig(1, 3)
            zr(imat+9) = ig(2, 3)
        else
!           lumped: half the mass and half the rotary inertia at each node
            kel = 0.d0
            do i = 1, 3
                kel(i, i) = 0.5d0*mtot
                kel(6+i, 6+i) = 0.5d0*mtot
                kel(3+i, 3+i) = 0.5d0*ri(i, i)
                kel(9+i, 9+i) = 0.5d0*ri(i, i)
            end do
            call store_sym(kel)
        end if
!
    case ('CHAR_MECA_PESA_R', 'CHAR_MECA_FR1D1D', 'CHAR_MECA_FF1D1D')
        ld = ld0
        if (option .eq. 'CHAR_MECA_PESA_R') then
            call jevech('PPESANR', 'L', ipesa)
            if (el%rho .eq. 0.d0) then
                call tecael(iadzi, iazk24)
                call utmess('F', 'POUTRECOURBE_3', sk=zk24(iazk24-1+3) (1:8))
            end if
            call gravity(ipesa, ld)
        else if (option .eq. 'CHAR_MECA_FR1D1D') then
            call jevech('PFR1D1D', 'L', iforc)
            call real_load(iforc, ld)
        else
            call jevech('PFF1D1D', 'L', iforc)
            call func_load(iforc, ld)
        end if
        call pco_loadvec(el, k22, g, ld, e0, f)
        call jevech('PVECTUR', 'E', ivect)
        zr(ivect:ivect+11) = f
!
    case ('CHAR_MECA_TEMP_R')
        call verifm('RIGI', npg, 1, '+', zi(imate), epsth, iret)
        e0(1) = epsth
        call pco_loadvec(el, k22, g, ld0, e0, f)
        call jevech('PVECTUR', 'E', ivect)
        zr(ivect:ivect+11) = f
!
    case ('CHAR_MECA_EPSI_R', 'CHAR_MECA_EPSI_F')
        vn = 0.d0
        if (option .eq. 'CHAR_MECA_EPSI_R') then
            call jevech('PEPSINR', 'L', idefi)
            e0(1) = zr(idefi)
            e0(5) = zr(idefi+1)
            e0(6) = zr(idefi+2)
            vn = zr(idefi+3:idefi+5)
        else
            call jevech('PEPSINF', 'L', idefi)
            call jevech('PINSTR', 'L', itemps)
            do i = 1, 3
                call fointe('FM', zk8(idefi+2+i), 0, ' ', [0.d0], vn(i), ier)
            end do
        end if
        if (any(vn .ne. 0.d0)) then
            call tecael(iadzi, iazk24)
            call utmess('F', 'POUTRECOURBE_4', sk=zk24(iazk24-1+3) (1:8))
        end if
        if (option .eq. 'CHAR_MECA_EPSI_R') then
            call pco_loadvec(el, k22, g, ld0, e0, f)
        else
!           functions of X, Y, Z, INST integrated along the arc
            fnam = (/zk8(idefi), zk8(idefi+1), zk8(idefi+2)/)
            call pco_loadvec(el, k22, g, ld0, e0, f, fnam, zr(itemps))
        end if
        call jevech('PVECTUR', 'E', ivect)
        zr(ivect:ivect+11) = f
!
    case ('RIGI_MECA_TANG', 'RAPH_MECA', 'FULL_MECA')
        call jevech('PCOMPOR', 'L', vk16=compor)
        rela_comp = compor(RELA_NAME)
        defo_comp = compor(DEFO)
        if (rela_comp .ne. 'ELAS' .or. defo_comp .ne. 'PETIT') then
            call utmess('F', 'POUTRECOURBE_5', nk=2, valk=[rela_comp, defo_comp])
        end if
        call behaviourOption(option, compor, lMatr, lVect, lVari, lSigm, codret)
        call jevech('PDEPLMR', 'L', idepm)
        call jevech('PDEPLPR', 'L', idepl)
        d = zr(idepm:idepm+11)+zr(idepl:idepl+11)
        if (lMatr) call store_sym(kel)
        if (lVect .or. lSigm) then
            call verifm('RIGI', npg, 1, '+', zi(imate), epsth, iret)
            e0(1) = epsth
            call pco_loadvec(el, k22, g, ld0, e0, fth)
            f = matmul(kel, d)-fth
            p2 = f(7:12)
            if (lVect) then
                call jevech('PVECTUR', 'E', ivect)
                zr(ivect:ivect+11) = f
            end if
            if (lSigm) then
                call pco_state(el, ld0, p2, npg, sv, sl)
                call jevech('PCONTPR', 'E', icont)
                do kp = 1, npg
                    zr(icont+6*(kp-1):icont+6*kp-1) = sl(:, kp)
                end do
            end if
        end if
        if (lVari) then
            call jevech('PVARIPR', 'E', ivari)
            zr(ivari) = 0.d0
        end if
        if (lSigm) then
            call jevech('PCODRET', 'E', icoret)
            zi(icoret) = 0
        end if
        if (option .eq. 'RIGI_MECA_TANG') then
            call tecach('NNO', 'PCOPRED', 'E', iret, iad=icoret)
            if (iret .eq. 0) zi(icoret) = 0
        end if
!
    case ('FORC_NODA')
!       from the internal forces at the Gauss points: the unloaded state is
!       S(s) = J(s) p2, so that each point gives p2 (mean of the points)
        call jevech('PSIEFR', 'L', icont)
        p2 = 0.d0
        do kp = 1, npg
            call pco_point(el, sv(kp), xmid, cl(1:3, 1:3))
            f(1:3) = matmul(cl(1:3, 1:3), zr(icont+6*(kp-1):icont+6*kp-4))
            f(4:6) = matmul(cl(1:3, 1:3), zr(icont+6*(kp-1)+3:icont+6*kp-1))
!           p2 = J(s)^-1 S: force unchanged, moment about x2
            p2(1:3) = p2(1:3)+f(1:3)/dble(npg)
            p2(4:6) = p2(4:6)+(f(4:6)-cross3(el%x2-xmid, f(1:3)))/dble(npg)
        end do
        call jevech('PVECTUR', 'E', ivect)
        zr(ivect:ivect+11) = matmul(g, p2)
!
    case ('SIEF_ELGA', 'DEGE_ELNO')
        call jevech('PDEPLAR', 'L', idepl)
        d = zr(idepl:idepl+11)
        call verifm('RIGI', npg, 1, '+', zi(imate), epsth, iret)
        e0(1) = epsth
        call pco_loadvec(el, k22, g, ld0, e0, fth)
        f = matmul(kel, d)-fth
        p2 = f(7:12)
        if (option .eq. 'SIEF_ELGA') then
            call pco_state(el, ld0, p2, npg, sv, sl)
            call jevech('PCONTRR', 'E', icont)
            do kp = 1, npg
                zr(icont+6*(kp-1):icont+6*kp-1) = sl(:, kp)
            end do
        else
!           generalised strains at nodes 1, 2, 3: Cl S + e0
            sv(1:3) = (/0.d0, el%leng, el%s3/)
            call pco_state(el, ld0, p2, 3_8, sv, sl)
            call jevech('PDEFOGR', 'E', ieff)
            do i = 1, 3
                call pco_compl(el, sv(i), cl)
                zr(ieff+6*(i-1):ieff+6*i-1) = matmul(cl, sl(:, i))+e0
            end do
        end if
!
    case ('EFGE_ELNO')
        call jevech('PDEPLAR', 'L', idepl)
        d = zr(idepl:idepl+11)
        call verifm('RIGI', npg, 1, '+', zi(imate), epsth, iret)
        e0(1) = epsth
        ld = ld0
        call tecach('NNO', 'PPESANR', 'L', iret, iad=ipesa)
        if (iret .eq. 0) call gravity(ipesa, ld)
        call tecach('NNO', 'PFR1D1D', 'L', iret, iad=iforc)
        if (iret .eq. 0) call real_load(iforc, ld)
        call tecach('NNO', 'PFF1D1D', 'L', iret, iad=iforc)
        if (iret .eq. 0) call func_load(iforc, ld)
        if (ld%lgrav .and. el%rho .eq. 0.d0) ld%lgrav = ASTER_FALSE
        call pco_loadvec(el, k22, g, ld, e0, f)
        f = matmul(kel, d)-f
!       inertia of a dynamic result
        suropt = ' '
        call tecach('NNO', 'PSUROPT', 'L', iret, iad=i)
        if (iret .eq. 0) suropt = zk24(i) (1:16)
        if (suropt(1:4) .eq. 'MASS') then
            call jevech('PCHDYNR', 'L', iacce)
            call pco_mass(el, k22, g, mel, mtot, xm, xi, ri)
            f = f+matmul(mel, zr(iacce:iacce+11))
            ld%ldyn = ASTER_TRUE
            ld%acc = zr(iacce:iacce+11)
            ld%k22 = k22
            ld%g = g
        end if
        p2 = f(7:12)
        sv(1:3) = (/0.d0, el%leng, el%s3/)
        call pco_state(el, ld, p2, 3_8, sv, sl)
        call jevech('PEFFORR', 'E', ieff)
        do i = 1, 3
            zr(ieff+6*(i-1):ieff+6*i-1) = sl(:, i)
        end do
!
    case default
        ASSERT(ASTER_FALSE)
    end select
!
999 continue
!
contains
!
! Symmetric matrix stored by rows of the lower triangle (PMATUUR).
    subroutine store_sym(a)
        real(kind=8), intent(in) :: a(12, 12)
        integer(kind=8) :: ii, jj, jm
        call jevech('PMATUUR', 'E', jm)
        jm = jm-1
        do ii = 1, 12
            do jj = 1, ii
                jm = jm+1
                zr(jm) = a(ii, jj)
            end do
        end do
    end subroutine store_sym
!
    function cross3(a, b) result(c)
        real(kind=8), intent(in) :: a(3), b(3)
        real(kind=8) :: c(3)
        c = (/a(2)*b(3)-a(3)*b(2), a(3)*b(1)-a(1)*b(3), a(1)*b(2)-a(2)*b(1)/)
    end function cross3
!
    subroutine gravity(jp, lg)
        integer(kind=8), intent(in) :: jp
        type(pco_load), intent(inout) :: lg
        real(kind=8) :: dir(3), nd
        dir = zr(jp+1:jp+3)
        nd = norm2(dir)
        if (nd .gt. 0.d0) then
            lg%lgrav = ASTER_TRUE
            lg%grav = zr(jp)*dir/nd
        end if
    end subroutine gravity
!
! FORCE_POUTRE by values: FX, FY, FZ, MX, MY, MZ, REP (0 global, 1 local).
    subroutine real_load(jf, lg)
        integer(kind=8), intent(in) :: jf
        type(pco_load), intent(inout) :: lg
        call tecach('NNO', 'PVITER', 'L', irep, iad=iloc)
        if (irep .eq. 0 .or. abs(zr(jf+6)) .gt. 1.001d0) then
            call tecael(iadzi, iazk24)
            call utmess('F', 'POUTRECOURBE_6', sk=zk24(iazk24-1+3) (1:8))
        end if
        if (any(zr(jf:jf+5) .ne. 0.d0)) then
            lg%lreal = ASTER_TRUE
            lg%q = zr(jf:jf+5)
            lg%lrloc = abs(zr(jf+6)) .ge. 1.d-3
        end if
    end subroutine real_load
!
! FORCE_POUTRE by functions: names of FX, ..., MZ and REP.
    subroutine func_load(jf, lg)
        integer(kind=8), intent(in) :: jf
        type(pco_load), intent(inout) :: lg
        integer(kind=8) :: jt
        if (zk8(jf+6) .eq. 'VENT') then
            call tecael(iadzi, iazk24)
            call utmess('F', 'POUTRECOURBE_6', sk=zk24(iazk24-1+3) (1:8))
        end if
        lg%lfunc = ASTER_TRUE
        lg%lfloc = zk8(jf+6) .eq. 'LOCAL'
        do jt = 1, 6
            lg%fname(jt) = zk8(jf+jt-1)
        end do
        call tecach('NNO', 'PINSTR', 'L', jt, iad=itemps)
        if (jt .eq. 0) then
            lg%linst = ASTER_TRUE
            lg%inst = zr(itemps)
        end if
    end subroutine func_load
!
end subroutine te0059
