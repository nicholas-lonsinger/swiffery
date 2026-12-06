// The right build does not compile this file's code, so it does not judge the import.
import Portable // expect left: unused-import import of 'Portable'

#if LEFT
func leftCode() {} // expect left: unused function 'leftCode()' // expect combined: unused function 'leftCode()'
#endif
