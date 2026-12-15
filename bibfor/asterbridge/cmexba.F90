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

subroutine cmexba(meshIn, meshOut, nbOcc)
    use crea_maillage_module
    implicit none
! ----------------------------------------------------------------------
!
!     CREA_MAILLAGE / EXTR_BARRE
!
!     Detaches the ends of segment cells (beams) from given nodes: for each
!     cell of GROUP_MA and each of its end nodes N in GROUP_NO, a new node
!     is created at N + EXCENTREMENT and becomes the end of the cell. The
!     original node keeps the other cells attached to it; AFFE_CHAR_LIAISON_BARRE
!     then ties the new node to it (end releases, rigid end offsets).
!
!     Every node of GROUP_NO must keep at least one cell that is not
!     detached from it, otherwise its degrees of freedom would be free.
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterf_types.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jedema.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jemarq.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/jexnum.h"
#include "asterfort/dismoi.h"
#include "asterfort/utmess.h"
!
    character(len=8), intent(in) :: meshIn, meshOut
    integer(kind=8), intent(in) :: nbOcc
!
    type(Mmesh) :: mesh
    character(len=24) :: grma, grno
    character(len=8) :: kv(2)
    integer(kind=8) :: iocc, nbret, nbma, nbno, i, j, k, numa, nno, ino, iret
    integer(kind=4) :: newno, nodek
    real(kind=8) :: ecc(3)
    integer(kind=8), allocatable :: nbtot(:), nbdet(:), mark(:, :)
    real(kind=8), allocatable :: off(:, :, :)
    integer(kind=8), pointer :: gma(:) => null(), gno(:) => null(), cnx(:) => null()
!
    call jemarq()
    call dismoi('NB_MA_MAILLA', meshIn, 'MAILLAGE', repi=nbma)
    call dismoi('NB_NO_MAILLA', meshIn, 'MAILLAGE', repi=nbno)
    allocate (nbtot(nbno), nbdet(nbno), mark(2, nbma), off(3, 2, nbma))
    nbtot = 0
    nbdet = 0
    mark = 0
    off = 0.d0
! number of cells attached to each node
    do numa = 1, nbma
        call jelira(jexnum(meshIn//'.CONNEX', numa), 'LONMAX', nno)
        call jeveuo(jexnum(meshIn//'.CONNEX', numa), 'L', vi=cnx)
        do i = 1, nno
            nbtot(cnx(i)) = nbtot(cnx(i))+1
        end do
    end do
! ends to detach
    do iocc = 1, nbOcc
        call getvtx('EXTR_BARRE', 'GROUP_MA', iocc=iocc, scal=grma, nbret=nbret)
        call getvtx('EXTR_BARRE', 'GROUP_NO', iocc=iocc, scal=grno, nbret=nbret)
        ecc = 0.d0
        call getvr8('EXTR_BARRE', 'EXCENTREMENT', iocc=iocc, nbval=3, vect=ecc, nbret=nbret)
        call jeexin(jexnom(meshIn//'.GROUPEMA', grma), iret)
        if (iret .eq. 0) call utmess('F', 'BARRE_11', sk=grma)
        call jeexin(jexnom(meshIn//'.GROUPENO', grno), iret)
        if (iret .eq. 0) call utmess('F', 'BARRE_22', sk=grno)
        call jeveuo(jexnom(meshIn//'.GROUPEMA', grma), 'L', vi=gma)
        call jeveuo(jexnom(meshIn//'.GROUPENO', grno), 'L', vi=gno)
        do j = 1, size(gma)
            numa = gma(j)
            call jelira(jexnum(meshIn//'.CONNEX', numa), 'LONMAX', nno)
            if (nno .ne. 2) call utmess('F', 'BARRE_23', sk=int_to_char8(numa))
            call jeveuo(jexnum(meshIn//'.CONNEX', numa), 'L', vi=cnx)
            do k = 1, 2
                if (findloc(gno, cnx(k), 1) .eq. 0) cycle
                if (mark(k, numa) .ne. 0) then
                    kv(1) = int_to_char8(numa)
                    kv(2) = int_to_char8(cnx(k))
                    call utmess('F', 'BARRE_24', nk=2, valk=kv)
                end if
                mark(k, numa) = cnx(k)
                off(:, k, numa) = ecc
                nbdet(cnx(k)) = nbdet(cnx(k))+1
            end do
        end do
    end do
    do ino = 1, nbno
        if (nbdet(ino) .gt. 0 .and. nbdet(ino) .ge. nbtot(ino)) then
            call utmess('F', 'BARRE_25', sk=int_to_char8(ino))
        end if
    end do
!
! - New nodes, cells reconnected
!
    call mesh%init(meshIn, convert_max=ASTER_FALSE)
    do numa = 1, nbma
        do k = 1, 2
            if (mark(k, numa) .eq. 0) cycle
            nodek = int(mark(k, numa), 4)
            newno = mesh%add_node(mesh%nodes(nodek)%coor+off(:, k, numa), &
                                  mesh%nodes(nodek)%owner)
            mesh%cells(numa)%nodes(k) = newno
            mesh%edges(mesh%cells(numa)%ss_id)%nodes(k) = newno
        end do
    end do
    call mesh%copy_mesh(meshOut)
    call mesh%clean()
    deallocate (nbtot, nbdet, mark, off)
    call jedema()
end subroutine cmexba
