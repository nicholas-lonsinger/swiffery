// The right build does not compile this file's code, which the left build does.
import Portable // expect left: unused-import import of 'Portable' // expect combined: unused-import import of 'Portable'

#if LEFT
func leftCode() {} // expect left: unused function 'leftCode()' // expect combined: unused function 'leftCode()'
#endif
