#if LEFT
import Portable // expect left: unused-import import of 'Portable' // expect combined: unused-import import of 'Portable'
// A module only the left build has.
import LeftLibrary // expect left: unused-import import of 'LeftLibrary' // expect combined: unused-import import of 'LeftLibrary'
#endif
