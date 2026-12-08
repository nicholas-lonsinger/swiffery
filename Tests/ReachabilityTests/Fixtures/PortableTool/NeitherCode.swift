// No build compiles this file's code, which may need the import.
import Portable

#if NEITHER // expect: unjudged clause no compilation compiled, until a build that compiles it is combined
func neitherCode() {}
#endif
