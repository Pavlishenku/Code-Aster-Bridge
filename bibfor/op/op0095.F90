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
! CALC_MATR_TANG: consistent tangent stiffness assembled at an equilibrium
! state of a nonlinear result (the prediction matrix of STAT_NON_LINE at
! that state), with the dualized conditions of the loads (Lagrange
! multipliers) and the eliminated ones (AFFE_CHAR_CINE). The follower loads
! of EXCIT (TYPE_CHARGE='SUIV') add their stiffness at the state, with their
! multiplier at the time of the state, as the Newton matrix of STAT_NON_LINE.
!
subroutine op0095()
    use listLoad_type
    use tangent_module, only: tang_state_t, tang_state_read, tang_elem, tang_check_matr, &
                              tang_incr_shell
    implicit none
#include "asterf_types.h"
#include "asterc/getres.h"
#include "asterfort/asmatr.h"
#include "asterfort/assert.h"
#include "asterfort/copisd.h"
#include "asterfort/detrsd.h"
#include "asterfort/getvid.h"
#include "asterfort/infmaj.h"
#include "asterfort/jedema.h"
#include "asterfort/jedetr.h"
#include "asterfort/jedupo.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jemarq.h"
#include "asterfort/jeveuo.h"
#include "asterfort/mecgme.h"
#include "asterfort/medime.h"
#include "asterfort/nmdoch.h"
#include "asterfort/reajre.h"
#include "asterfort/vtzero.h"
#include "asterfort/wkvect.h"
!
    character(len=8) :: resu
    character(len=14) :: nume
    character(len=16) :: concep, nomcmd
    character(len=19) :: matass, dincr
    character(len=19), allocatable :: list_matr(:)
    character(len=19), parameter :: merigi = '&&OP0095.MERIGI', mediri = '&&OP0095.MEDIRI'
    character(len=19), parameter :: mesuiv = '&&OP0095.MESUIV'
    character(len=19), parameter :: dshell = '&&OP0095.DSHELL'
    character(len=24), parameter :: licoef = '&&OP0095.LICOEF'
    character(len=2) :: k2
    character(len=24), pointer :: relr(:) => null()
    real(kind=8), pointer :: suivCoef(:) => null(), coef(:) => null()
    integer(kind=8) :: iret, nbSuiv, iSuiv, nbMatr
    character(len=19), parameter :: listLoad = '&&OP0095.LISTLOAD'
    type(tang_state_t) :: st
    type(ListLoad_Prep) :: listLoadPrep
    integer(kind=8) :: n
!
    call jemarq()
    call infmaj()
    call getres(matass, concep, nomcmd)
    call getvid(' ', 'RESULTAT', scal=resu, nbret=n)
    call getvid(' ', 'NUME_DDL', scal=nume, nbret=n)
!
    call tang_state_read(resu, ' ', st)
    call tang_check_matr(st)
!
! - Tangent elementary matrices with a zero displacement increment
    dincr = '&&OP0095.DINCR'
    call copisd('CHAMP_GD', 'V', st%disp, dincr)
    call vtzero(dincr)
    call tang_incr_shell(st, dincr, dshell)
    call tang_elem(st, 'RIGI_MECA_TANG', dshell, merigi, ' ')
!
! - Dualized conditions of the loads
    listLoadPrep%model = st%model
    call nmdoch(listLoadPrep, listLoad, 'V')
    call medime('V', 'ZERO', st%model//'                ', listLoad, mediri)
!
! - Follower loads: stiffness at the state, one elementary matrix per load with its
!   multiplier at the time of the state
    call mecgme('S', st%model, st%cara, st%chmat, st%mateco, st%compor, listLoad, &
                st%time, st%time, st%disp, dincr, mesuiv)
    nbSuiv = 0
    call jeexin(mesuiv(1:15)//'.COEF', iret)
    if (iret .ne. 0) then
        call jelira(mesuiv(1:15)//'.COEF', 'LONUTI', nbSuiv)
        call jeveuo(mesuiv(1:19)//'.RELR', 'L', vk24=relr)
        call jeveuo(mesuiv(1:15)//'.COEF', 'L', vr=suivCoef)
    end if
    ASSERT(nbSuiv .le. 99)
!
! - Assembly (the kinematic loads of the list are eliminated)
    nbMatr = 2+nbSuiv
    allocate (list_matr(nbMatr))
    call wkvect(licoef, 'V V R', nbMatr, vr=coef)
    list_matr(1) = merigi
    list_matr(2) = mediri
    coef(1:2) = 1.d0
    do iSuiv = 1, nbSuiv
        write (k2, '(I2.2)') iSuiv
        list_matr(2+iSuiv) = '&&OP95'//k2
        call jedupo(mesuiv(1:19)//'.RERR', 'V', list_matr(2+iSuiv)//'.RERR', ASTER_TRUE)
        call reajre(list_matr(2+iSuiv), relr(iSuiv), 'V')
        coef(2+iSuiv) = suivCoef(iSuiv)
    end do
    call asmatr(nbMatr, list_matr, licoef, nume, listLoad, 'ZERO', 'G', 1_8, matass)
!
    do iSuiv = 1, nbSuiv
        call jedetr(list_matr(2+iSuiv)//'.RELR')
        call jedetr(list_matr(2+iSuiv)//'.RERR')
    end do
    deallocate (list_matr)
    call jedetr(licoef)
    call detrsd('MATR_ELEM', merigi)
    call detrsd('MATR_ELEM', mediri)
    call detrsd('MATR_ELEM', mesuiv)
    call detrsd('CHAMP_GD', dincr)
    call detrsd('CHAMP_GD', dshell)
    call jedema()
end subroutine
