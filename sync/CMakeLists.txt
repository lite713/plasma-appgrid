cmake_minimum_required(VERSION 3.16)

project(appgridsync VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

include(GNUInstallDirs)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml)
find_package(KF6WindowSystem REQUIRED)
find_package(KF6Service REQUIRED)

add_library(appgridsync MODULE
    windoweffects.cpp
    appcategories.cpp
    plugin.cpp
)

target_link_libraries(appgridsync PRIVATE
    Qt6::Core
    Qt6::Qml
    Qt6::Gui
    KF6::WindowSystem
    KF6::Service
)

if(NOT DEFINED QT6_INSTALL_QML)
    set(QT6_INSTALL_QML "${CMAKE_INSTALL_LIBDIR}/qt6/qml")
endif()
install(TARGETS appgridsync DESTINATION ${QT6_INSTALL_QML}/org/kde/appgrid)
install(FILES qmldir DESTINATION ${QT6_INSTALL_QML}/org/kde/appgrid)
