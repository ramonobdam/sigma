# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

# Sigma Qt Test based test suite containing unit tests and end-to-end regression
# tests.

find_package( Qt6 REQUIRED COMPONENTS Test Concurrent QmlIntegration QuickTest )

set( SIGMA_SRC_DIR ${CMAKE_SOURCE_DIR}/src )

# Static library with the Core and Orchestration layer sources, shared by all
# unit test executables. The GUI-only (windowscaptionhelper) and CLI-only
# (commandlineinterface) sources, as well as main.cpp, are intentionally
# excluded since they are outside the scope of these unit tests.
add_library( SigmaCore STATIC
    ${SIGMA_SRC_DIR}/applicationsettings.cpp
    ${SIGMA_SRC_DIR}/applicationsettings.h
    ${SIGMA_SRC_DIR}/budgetmodel.cpp
    ${SIGMA_SRC_DIR}/budgetmodel.h
    ${SIGMA_SRC_DIR}/correlation.cpp
    ${SIGMA_SRC_DIR}/correlation.h
    ${SIGMA_SRC_DIR}/data.cpp
    ${SIGMA_SRC_DIR}/data.h
    ${SIGMA_SRC_DIR}/datatype.h
    ${SIGMA_SRC_DIR}/densitycurve.cpp
    ${SIGMA_SRC_DIR}/densitycurve.h
    ${SIGMA_SRC_DIR}/diffutil.cpp
    ${SIGMA_SRC_DIR}/diffutil.h
    ${SIGMA_SRC_DIR}/distribution.cpp
    ${SIGMA_SRC_DIR}/distribution.h
    ${SIGMA_SRC_DIR}/inputcalculator.cpp
    ${SIGMA_SRC_DIR}/inputcalculator.h
    ${SIGMA_SRC_DIR}/inputparameter.cpp
    ${SIGMA_SRC_DIR}/inputparameter.h
    ${SIGMA_SRC_DIR}/jsondiff.h
    ${SIGMA_SRC_DIR}/mathconstants.h
    ${SIGMA_SRC_DIR}/mixedcopulasampler.hpp
    ${SIGMA_SRC_DIR}/model.hpp
    ${SIGMA_SRC_DIR}/modelcontrol.hpp
    ${SIGMA_SRC_DIR}/montecarlo.cpp
    ${SIGMA_SRC_DIR}/montecarlo.h
    ${SIGMA_SRC_DIR}/outputmodel.cpp
    ${SIGMA_SRC_DIR}/outputmodel.h
    ${SIGMA_SRC_DIR}/outputparameter.cpp
    ${SIGMA_SRC_DIR}/outputparameter.h
    ${SIGMA_SRC_DIR}/parameter.cpp
    ${SIGMA_SRC_DIR}/parameter.h
    ${SIGMA_SRC_DIR}/record.h
    ${SIGMA_SRC_DIR}/resultsmodel.cpp
    ${SIGMA_SRC_DIR}/resultsmodel.h
    ${SIGMA_SRC_DIR}/samplebatch.cpp
    ${SIGMA_SRC_DIR}/samplebatch.h
    ${SIGMA_SRC_DIR}/samplewriter.cpp
    ${SIGMA_SRC_DIR}/samplewriter.h
    ${SIGMA_SRC_DIR}/settings.cpp
    ${SIGMA_SRC_DIR}/settings.h
    ${SIGMA_SRC_DIR}/statistics.cpp
    ${SIGMA_SRC_DIR}/statistics.h
    ${SIGMA_SRC_DIR}/stringutils.cpp
    ${SIGMA_SRC_DIR}/stringutils.h
    ${SIGMA_SRC_DIR}/transaction.cpp
    ${SIGMA_SRC_DIR}/transaction.h
    ${SIGMA_SRC_DIR}/uncertaintycalculation.cpp
    ${SIGMA_SRC_DIR}/uncertaintycalculation.h
    ${SIGMA_SRC_DIR}/uncertaintycomponent.cpp
    ${SIGMA_SRC_DIR}/uncertaintycomponent.h
    ${SIGMA_SRC_DIR}/undohistorymodel.cpp
    ${SIGMA_SRC_DIR}/undohistorymodel.h
    ${SIGMA_SRC_DIR}/undostack.cpp
    ${SIGMA_SRC_DIR}/undostack.h
)

# CMAKE_SOURCE_DIR is added so that the project-root-relative includes used
# throughout src/ (e.g. "third_party/exprtk/exprtk.hpp") resolve correctly,
# just like they do for the Sigma target itself.
target_include_directories( SigmaCore PUBLIC
    ${CMAKE_SOURCE_DIR}
    ${SIGMA_SRC_DIR}
)

target_link_libraries( SigmaCore PUBLIC
    Qt6::Core
    Qt6::Concurrent
    Qt6::QmlIntegration
    ThirdParty
)

# Helper function that declares one Qt Test executable per tst_*.cpp file and
# registers it with CTest.
function( sigma_add_test test_name )
    add_executable( ${test_name} ${test_name}.cpp )
    target_link_libraries( ${test_name} PRIVATE SigmaCore Qt6::Test )
    add_test( NAME ${test_name} COMMAND ${test_name} )
    # Run without a display (offscreen platform). The tests that use settings
    # keep them away from the real user configuration themselves (QSettings
    # organization/application name or QStandardPaths test mode).
    set_tests_properties( ${test_name} PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen"
    )
endfunction()

sigma_add_test( tst_distribution )
sigma_add_test( tst_densitycurve )
sigma_add_test( tst_statistics )
sigma_add_test( tst_stringutils )
sigma_add_test( tst_model )
sigma_add_test( tst_inputparameter )
sigma_add_test( tst_inputcalculator )
sigma_add_test( tst_correlation )
sigma_add_test( tst_uncertaintycomponent )
sigma_add_test( tst_outputparameter )
sigma_add_test( tst_outputmodel )
sigma_add_test( tst_samplebatch )
sigma_add_test( tst_samplewriter )
sigma_add_test( tst_mixedcopulasampler )
sigma_add_test( tst_montecarlo )
sigma_add_test( tst_diffutil )
sigma_add_test( tst_uncertaintycalculation )
sigma_add_test( tst_projectfilemonitor )

# Qt Quick tests of the QML components: tst_qml runs all qml/tst_*.qml files
# (found by the runner itself; they're listed here to show them in IDEs). It
# uses the QML module 'Sigma' of the application (library SigmaLib) with the
# real application logic.
add_executable( tst_qml
    qml/tst_qml.cpp
    qml/ParentWindow.qml
    qml/TestHelpers.qml
    qml/tst_basewindow.qml
    qml/tst_colorbehavior.qml
    qml/tst_comboboxlistmodel.qml
    qml/tst_contextmenus.qml
    qml/tst_correlationeditwindow.qml
    qml/tst_correlationswindow.qml
    qml/tst_densitygraph.qml
    qml/tst_graphaxisx.qml
    qml/tst_graphticklabel.qml
    qml/tst_iconmessage.qml
    qml/tst_inputcalculatorwindow.qml
    qml/tst_inputparamwindow.qml
    qml/tst_main.qml
    qml/tst_menustate.qml
    qml/tst_outputparamwindow.qml
    qml/tst_projectfilechanged.qml
    qml/tst_projectfilemonitor.qml
    qml/tst_properties.qml
    qml/tst_settingswindow.qml
    qml/tst_setup.qml
    qml/tst_sigmatabbar.qml
    qml/tst_sigmatextarea.qml
    qml/tst_symbolcombobox.qml
    qml/tst_symbolfield.qml
    qml/tst_tables.qml
    qml/tst_textcursor.qml
    qml/tst_undohistorywindow.qml
)

target_link_libraries( tst_qml PRIVATE
    SigmaLib
    SigmaLibplugin
    Qt6::QuickTest
    Qt6::Test
)

target_compile_definitions( tst_qml PRIVATE
    QUICK_TEST_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}/qml"
)

add_test( NAME tst_qml COMMAND tst_qml )
set_tests_properties( tst_qml PROPERTIES
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_CONTROLS_HOVER_ENABLED=1"
)

# The end-to-end regression tests on all demo projects
add_executable( tst_demoprojects
    tst_demoprojects.cpp
    regressionconfig.cpp
    regressionconfig.h
    resultcomparator.cpp
    resultcomparator.h
    # The configuration of the demo projects (not compiled, listed so it can
    # be edited in IDEs, e.g. Qt Creator)
    demo_projects.json
)

target_link_libraries( tst_demoprojects PRIVATE Qt6::Test )

# The regression tests run the Sigma executable as a separate process
add_dependencies( tst_demoprojects Sigma )

target_compile_definitions( tst_demoprojects PRIVATE
    SIGMA_EXECUTABLE="$<TARGET_FILE:Sigma>"
    SIGMA_REGRESSION_CONFIG="${CMAKE_SOURCE_DIR}/tests/demo_projects.json"
)

add_test( NAME demo_projects COMMAND tst_demoprojects )
set_tests_properties( demo_projects PROPERTIES TIMEOUT 3600 )

# The tests of the command-line interface, which run the Sigma executable as a
# separate process
add_executable( tst_commandlineinterface tst_commandlineinterface.cpp )
target_link_libraries( tst_commandlineinterface PRIVATE Qt6::Test )
add_dependencies( tst_commandlineinterface Sigma )
target_compile_definitions( tst_commandlineinterface PRIVATE
    SIGMA_EXECUTABLE="$<TARGET_FILE:Sigma>"
)
add_test( NAME tst_commandlineinterface COMMAND tst_commandlineinterface )

# The tests of the Python module in python/, which run the Sigma executable of
# this build. They're only added when Python 3.10 or later is found: set
# Python3_EXECUTABLE to use another Python installation.
find_package( Python3 3.10 COMPONENTS Interpreter )
set( SIGMA_PYTHON_DIR ${CMAKE_SOURCE_DIR}/python )
if ( Python3_Interpreter_FOUND )
    add_test(
        NAME python_module
        COMMAND ${Python3_EXECUTABLE} -m unittest discover
            -s ${SIGMA_PYTHON_DIR}/tests -v
    )
    # The module is imported from the source folder, without writing
    # __pycache__ folders in it
    set( SIGMA_PYTHON_TEST_ENVIRONMENT
        "SIGMA_EXECUTABLE=$<TARGET_FILE:Sigma>"
        "PYTHONPATH=${SIGMA_PYTHON_DIR}/src"
        "PYTHONDONTWRITEBYTECODE=1"
    )
    set_tests_properties( python_module PROPERTIES
        ENVIRONMENT "${SIGMA_PYTHON_TEST_ENVIRONMENT}"
    )
else()
    message( STATUS "Python 3.10 or later not found: the tests of the Python "
        "module are not added. Set Python3_EXECUTABLE to add them." )
endif()

# The files of the Python module, listed so they can be edited in IDEs (e.g. Qt
# Creator). Nothing is built for this target.
add_custom_target( SigmaPythonFiles SOURCES
    ${SIGMA_PYTHON_DIR}/LICENSE
    ${SIGMA_PYTHON_DIR}/pyproject.toml
    ${SIGMA_PYTHON_DIR}/src/sigma_uncertainty/__init__.py
    ${SIGMA_PYTHON_DIR}/src/sigma_uncertainty/_errors.py
    ${SIGMA_PYTHON_DIR}/src/sigma_uncertainty/_executable.py
    ${SIGMA_PYTHON_DIR}/src/sigma_uncertainty/_runner.py
    ${SIGMA_PYTHON_DIR}/tests/_support.py
    ${SIGMA_PYTHON_DIR}/tests/test_errors.py
    ${SIGMA_PYTHON_DIR}/tests/test_executable.py
    ${SIGMA_PYTHON_DIR}/tests/test_package.py
    ${SIGMA_PYTHON_DIR}/tests/test_runner.py
)
