cmake_minimum_required(VERSION 3.21)
project(dialtone LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Gui Quick WebEngineQuick Multimedia DBus)
# floating panels (incoming call, notifications) stay on top as the desktop's own do
find_package(LayerShellQt REQUIRED)

add_executable(dialtone main.cpp core.cpp core.hpp phone.cpp phone.hpp)
target_link_libraries(dialtone PRIVATE Qt6::Gui Qt6::Quick Qt6::WebEngineQuick Qt6::Multimedia Qt6::DBus LayerShellQt::Interface)
# where the QML, the pictures and the chat style are while it runs from the source tree
target_compile_definitions(dialtone PRIVATE DIALTONE_PROJECT_DIR="${CMAKE_CURRENT_SOURCE_DIR}/..")
