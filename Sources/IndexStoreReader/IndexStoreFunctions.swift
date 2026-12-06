internal import CIndexStore

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif os(Windows)
import Foundation
import WinSDK
#else
#error("Loading libIndexStore is not implemented for this platform")
#endif

/// The `libIndexStore` functions the reader calls, resolved from a library loaded at runtime.
///
/// Each is in every library since index store API 0.11 (2018); a function added later is resolved as optional,
/// so that an older library loses only what needs it.
struct IndexStoreFunctions: Sendable {
    let errorGetDescription: swiffery_indexstore_error_get_description_fn
    let errorDispose: swiffery_indexstore_error_dispose_fn
    let formatVersion: swiffery_indexstore_format_version_fn
    let storeCreate: swiffery_indexstore_store_create_fn
    let storeDispose: swiffery_indexstore_store_dispose_fn
    let unitReaderCreate: swiffery_indexstore_unit_reader_create_fn
    let unitReaderDispose: swiffery_indexstore_unit_reader_dispose_fn
    let unitReaderIsSystemUnit: swiffery_indexstore_unit_reader_is_system_unit_fn
    let unitReaderHasMainFile: swiffery_indexstore_unit_reader_has_main_file_fn
    let unitReaderGetMainFile: swiffery_indexstore_unit_reader_get_main_file_fn
    let unitReaderGetModuleName: swiffery_indexstore_unit_reader_get_module_name_fn
    let unitReaderGetWorkingDir: swiffery_indexstore_unit_reader_get_working_dir_fn
    let unitReaderGetOutputFile: swiffery_indexstore_unit_reader_get_output_file_fn
    let unitReaderGetTarget: swiffery_indexstore_unit_reader_get_target_fn
    let unitReaderDependenciesApply: swiffery_indexstore_unit_reader_dependencies_apply_f_fn
    let unitDependencyGetKind: swiffery_indexstore_unit_dependency_get_kind_fn
    let unitDependencyIsSystem: swiffery_indexstore_unit_dependency_is_system_fn
    let unitDependencyGetFilePath: swiffery_indexstore_unit_dependency_get_filepath_fn
    let unitDependencyGetModuleName: swiffery_indexstore_unit_dependency_get_modulename_fn
    let unitDependencyGetName: swiffery_indexstore_unit_dependency_get_name_fn
    let recordReaderCreate: swiffery_indexstore_record_reader_create_fn
    let recordReaderDispose: swiffery_indexstore_record_reader_dispose_fn
    let recordReaderSymbolsApply: swiffery_indexstore_record_reader_symbols_apply_f_fn
    let recordReaderOccurrencesApply: swiffery_indexstore_record_reader_occurrences_apply_f_fn
    let symbolGetUSR: swiffery_indexstore_symbol_get_usr_fn
    let symbolGetName: swiffery_indexstore_symbol_get_name_fn
    let symbolGetKind: swiffery_indexstore_symbol_get_kind_fn
    let symbolGetSubkind: swiffery_indexstore_symbol_get_subkind_fn
    let symbolGetProperties: swiffery_indexstore_symbol_get_properties_fn
    let symbolGetLanguage: swiffery_indexstore_symbol_get_language_fn
    let occurrenceGetSymbol: swiffery_indexstore_occurrence_get_symbol_fn
    let occurrenceGetRoles: swiffery_indexstore_occurrence_get_roles_fn
    let occurrenceGetLineColumn: swiffery_indexstore_occurrence_get_line_col_fn
    let occurrenceRelationsApply: swiffery_indexstore_occurrence_relations_apply_f_fn
    let relationGetSymbol: swiffery_indexstore_symbol_relation_get_symbol_fn
    let relationGetRoles: swiffery_indexstore_symbol_relation_get_roles_fn

    /// Loads the library at `path` for the rest of the process and resolves its functions.
    init(libraryAt path: String) throws {
        let address = try Self.load(path)
        func resolve<Function>(_ name: String) throws -> Function {
            guard let pointer = address(name) else {
                throw IndexStoreError("\(path) has no function \(name), so it is not a libIndexStore")
            }
            return unsafeBitCast(pointer, to: Function.self)
        }
        errorGetDescription = try resolve("indexstore_error_get_description")
        errorDispose = try resolve("indexstore_error_dispose")
        formatVersion = try resolve("indexstore_format_version")
        storeCreate = try resolve("indexstore_store_create")
        storeDispose = try resolve("indexstore_store_dispose")
        unitReaderCreate = try resolve("indexstore_unit_reader_create")
        unitReaderDispose = try resolve("indexstore_unit_reader_dispose")
        unitReaderIsSystemUnit = try resolve("indexstore_unit_reader_is_system_unit")
        unitReaderHasMainFile = try resolve("indexstore_unit_reader_has_main_file")
        unitReaderGetMainFile = try resolve("indexstore_unit_reader_get_main_file")
        unitReaderGetModuleName = try resolve("indexstore_unit_reader_get_module_name")
        unitReaderGetWorkingDir = try resolve("indexstore_unit_reader_get_working_dir")
        unitReaderGetOutputFile = try resolve("indexstore_unit_reader_get_output_file")
        unitReaderGetTarget = try resolve("indexstore_unit_reader_get_target")
        unitReaderDependenciesApply = try resolve("indexstore_unit_reader_dependencies_apply_f")
        unitDependencyGetKind = try resolve("indexstore_unit_dependency_get_kind")
        unitDependencyIsSystem = try resolve("indexstore_unit_dependency_is_system")
        unitDependencyGetFilePath = try resolve("indexstore_unit_dependency_get_filepath")
        unitDependencyGetModuleName = try resolve("indexstore_unit_dependency_get_modulename")
        unitDependencyGetName = try resolve("indexstore_unit_dependency_get_name")
        recordReaderCreate = try resolve("indexstore_record_reader_create")
        recordReaderDispose = try resolve("indexstore_record_reader_dispose")
        recordReaderSymbolsApply = try resolve("indexstore_record_reader_symbols_apply_f")
        recordReaderOccurrencesApply = try resolve("indexstore_record_reader_occurrences_apply_f")
        symbolGetUSR = try resolve("indexstore_symbol_get_usr")
        symbolGetName = try resolve("indexstore_symbol_get_name")
        symbolGetKind = try resolve("indexstore_symbol_get_kind")
        symbolGetSubkind = try resolve("indexstore_symbol_get_subkind")
        symbolGetProperties = try resolve("indexstore_symbol_get_properties")
        symbolGetLanguage = try resolve("indexstore_symbol_get_language")
        occurrenceGetSymbol = try resolve("indexstore_occurrence_get_symbol")
        occurrenceGetRoles = try resolve("indexstore_occurrence_get_roles")
        occurrenceGetLineColumn = try resolve("indexstore_occurrence_get_line_col")
        occurrenceRelationsApply = try resolve("indexstore_occurrence_relations_apply_f")
        relationGetSymbol = try resolve("indexstore_symbol_relation_get_symbol")
        relationGetRoles = try resolve("indexstore_symbol_relation_get_roles")
    }

    /// Loads the library at `path`, never to unload it, and returns its function lookup.
    private static func load(_ path: String) throws -> (String) -> UnsafeMutableRawPointer? {
        #if os(Windows)
        // The DLL's own dependencies are then searched for in its directory and the system's, never in the current
        // directory or on PATH; that search needs the DLL's path fully qualified.
        let fullPath = URL(fileURLWithPath: path).fileSystemPath
        let flags = DWORD(LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS)
        guard let module = fullPath.withCString(encodedAs: UTF16.self, { LoadLibraryExW($0, nil, flags) }) else {
            throw IndexStoreError(
                "could not load libIndexStore from \(fullPath): LoadLibraryExW failed with error \(GetLastError())")
        }
        return { name in GetProcAddress(module, name).map { unsafeBitCast($0, to: UnsafeMutableRawPointer.self) } }
        #else
        guard let handle = dlopen(path, RTLD_NOW | RTLD_LOCAL) else {
            let reason = dlerror().map { String(cString: $0) } ?? "dlopen failed"
            throw IndexStoreError("could not load libIndexStore from \(path): \(reason)")
        }
        return { name in dlsym(handle, name) }
        #endif
    }
}
