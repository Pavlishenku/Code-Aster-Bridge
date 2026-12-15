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

interface
    subroutine nm1dfv(fami, kpg, ksp, imate, materi, option, instam, instap, depsm, sigm, vim, &
                      sigp, vip, dsde)
        character(len=*), intent(in) :: fami, materi
        integer(kind=8), intent(in) :: kpg, ksp, imate
        character(len=16), intent(in) :: option
        real(kind=8), intent(in) :: instam, instap, depsm, sigm, vim(*)
        real(kind=8), intent(out) :: sigp, vip(*), dsde
    end subroutine nm1dfv
end interface
