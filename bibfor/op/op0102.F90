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
subroutine op0102()
!
    use shell_effect_module, only: effect_t, eff_read, eff_value
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR POST_POINT_CHAUD
!
!     Stresses at the faces of the shells and structural stresses at weld
!     toes (shell_effect_module) from the field EFGE_ELNO of a result: a
!     table NUME_ORDRE, INST and one column per effect.
!
! ----------------------------------------------------------------------
#include "asterf_types.h"
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/celces.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/getvid.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/jedema.h"
#include "asterfort/jemarq.h"
#include "asterfort/rsadpa.h"
#include "asterfort/rsexch.h"
#include "asterfort/rslesd.h"
#include "asterfort/rsorac.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/titre.h"
#include "asterfort/utmess.h"
!
    character(len=8) :: resu, resuin, model, chmat, cara, mesh, k8b, caraIn, vk(1)
    character(len=16) :: concep, nomcmd
    character(len=19) :: field
    character(len=19), parameter :: ces = '&&OP0102.EFGE'
    character(len=16), allocatable :: nomeff(:), nompar(:)
    character(len=3), allocatable :: typpar(:)
    integer(kind=8) :: neff, ie, i, n, nbordr, iret, jinst, tord(1), vi(1)
    integer(kind=8), allocatable :: ordr(:)
    real(kind=8), allocatable :: rv(:)
    complex(kind=8) :: c16b, vc(1)
    type(effect_t), allocatable :: eff(:)
!
    call jemarq()
    call infmaj()
    call getres(resu, concep, nomcmd)
    call getvid(' ', 'RESULTAT', scal=resuin, nbret=n)
    caraIn = ' '
    call getvid(' ', 'CARA_ELEM', scal=caraIn, nbret=n)
    call getfac('EFFET', neff)
!
    call rsorac(resuin, 'LONUTI', 0_8, 0.d0, k8b, c16b, 0.d0, 'ABSOLU', tord, 1_8, n)
    nbordr = tord(1)
    allocate (ordr(nbordr))
    call rsorac(resuin, 'TOUT_ORDRE', 0_8, 0.d0, k8b, c16b, 0.d0, 'ABSOLU', ordr, nbordr, n)
    call rslesd(resuin, ordr(1), model_=model, materi_=chmat, cara_elem_=cara)
    if (caraIn .ne. ' ') cara = caraIn
    if (cara .eq. ' ') call utmess('F', 'LIGNEINFL_26', sk=resuin)
    call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
!
    allocate (nomeff(neff), eff(neff), nompar(neff+2), typpar(neff+2), rv(neff+1))
    do ie = 1, neff
        call getvtx('EFFET', 'NOM', iocc=ie, scal=nomeff(ie), nbret=n)
        call eff_read(ie, mesh, cara, eff(ie))
    end do
    nompar(1:2) = [character(len=16) :: 'NUME_ORDRE', 'INST']
    nompar(3:) = nomeff
    typpar = 'R'
    typpar(1) = 'I'
    call tbcrsd(resu, 'G')
    call titre()
    call tbajpa(resu, neff+2, nompar, typpar)
    vk(1) = ' '
    vc(1) = dcmplx(0.d0, 0.d0)
    do i = 1, nbordr
        call rsexch(' ', resuin, 'EFGE_ELNO', ordr(i), field, iret)
        if (iret .ne. 0) call utmess('F', 'LIGNEINFL_27', sk=resuin, si=ordr(i))
        call detrsd('CHAM_ELEM_S', ces)
        call celces(field, 'V', ces)
        call rsadpa(resuin, 'L', 1_8, 'INST', ordr(i), 0_8, sjv=jinst)
        vi(1) = ordr(i)
        rv(1) = zr(jinst)
        do ie = 1, neff
            rv(ie+1) = eff_value(eff(ie), ces, nomeff(ie))
        end do
        call tbajli(resu, neff+2, nompar, vi, rv, vc, vk, 0_8)
    end do
    call detrsd('CHAM_ELEM_S', ces)
    deallocate (nomeff, eff, nompar, typpar, rv, ordr)
    call jedema()
end subroutine op0102
