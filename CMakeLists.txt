cmake_minimum_required(VERSION 3.21)

project(elixir-client VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_AUTOUIC ON)

find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Qml Quick QuickControls2 Network)
find_package(MpvQt REQUIRED)
include(CheckIncludeFileCXX)
include(CTest)

get_filename_component(MPVQT_PREFIX "${MpvQt_DIR}/../../.." ABSOLUTE)
find_path(
    MPVQT_INCLUDE_ROOT
    NAMES MpvQt/mpvabstractitem.h
    HINTS "${MPVQT_PREFIX}/include"
    REQUIRED)

option(
    ELIXIR_ALLOW_INSECURE_CREDENTIAL_STORAGE
    "Allow development-only plaintext refresh-token storage on platforms without a credential vault"
    OFF)
option(
    ELIXIR_BUILD_PREVIEW
    "Build elixir-client-preview: a development-only launcher that runs the app with private settings against the stand-in server. Never packaged."
    OFF)
option(
    ELIXIR_ENABLE_CLIENT_COVERAGE
    "Instrument client unit-test targets and enable the elixir-client-coverage report target"
    OFF)

qt_standard_project_setup()

set(SOURCES
    src/main.cpp
    src/backend/ControlPlaneClient.cpp
    src/backend/KeyedListModel.cpp
    src/backend/LibraryModel.cpp
    src/backend/PlayerController.cpp
    src/backend/ServerDiscovery.cpp
    src/backend/ServerListModel.cpp
    resources/qml.qrc
)

add_library(elixir-client-auth STATIC
    src/backend/ApiClient.cpp
    src/backend/ApiClientMarketplace.cpp
    src/backend/ApiClientTickets.cpp
    src/backend/CredentialStore.cpp
    src/backend/SessionManager.cpp
)

target_include_directories(elixir-client-auth PUBLIC src)
target_link_libraries(elixir-client-auth PUBLIC Qt6::Core Qt6::Network)

add_library(elixir-client-live STATIC
    src/live/LiveApiClient.cpp
    src/live/LiveApiClient.h
    src/live/LiveCatalogModel.cpp
    src/live/LiveCatalogModel.h
    src/live/LibraryArtworkReply.cpp
    src/live/LibraryArtworkReply.h
    src/live/LiveQmlNetworkAccessManagerFactory.cpp
    src/live/LiveQmlNetworkAccessManagerFactory.h
    src/live/LiveTypes.cpp
    src/live/LiveTypes.h
)
target_include_directories(elixir-client-live PUBLIC src)
target_link_libraries(
    elixir-client-live
    PUBLIC elixir-client-auth Qt6::Core Qt6::Network Qt6::Qml)
if(CMAKE_CXX_COMPILER_ID MATCHES "Clang|GNU")
    target_compile_options(
        elixir-client-live
        PRIVATE -Wall -Wextra -Wpedantic -Wconversion -Wsign-conversion)
endif()

add_library(elixir-client-live-player STATIC
    src/backend/LivePlaybackTarget.h
    src/backend/LivePlayerController.cpp
    src/backend/LivePlayerController.h
    src/backend/MpvItem.cpp
    src/backend/MpvItem.h
)
target_include_directories(elixir-client-live-player PUBLIC src)
target_include_directories(
    elixir-client-live-player SYSTEM PRIVATE ${MPVQT_INCLUDE_ROOT})
target_link_libraries(
    elixir-client-live-player
    PUBLIC elixir-client-live Qt6::Core Qt6::Quick MpvQt::MpvQt)
if(CMAKE_CXX_COMPILER_ID MATCHES "Clang|GNU")
    target_compile_options(
        elixir-client-live-player
        PRIVATE -Wall -Wextra -Wpedantic -Wconversion -Wsign-conversion)
endif()

if(ELIXIR_ALLOW_INSECURE_CREDENTIAL_STORAGE)
    target_compile_definitions(
        elixir-client-auth
        PRIVATE $<$<CONFIG:Debug>:ELIXIR_ALLOW_INSECURE_CREDENTIAL_STORAGE=1>)
endif()

if(APPLE)
    find_library(SECURITY_FRAMEWORK Security REQUIRED)
    target_link_libraries(elixir-client-auth PRIVATE ${SECURITY_FRAMEWORK})
endif()

qt_add_executable(elixir-client ${SOURCES})

function(elixir_configure_application target)
    target_include_directories(${target} PRIVATE src)
    target_include_directories(${target} SYSTEM PRIVATE ${MPVQT_INCLUDE_ROOT})
    target_link_libraries(${target}
        PRIVATE
        Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Network
        elixir-client-auth elixir-client-live elixir-client-live-player
        MpvQt::MpvQt
    )
    if(APPLE)
        target_compile_definitions(${target} PRIVATE ELIXIR_HAS_DNSSD=1)
    else()
        check_include_file_cxx(dns_sd.h ELIXIR_HAS_DNSSD_HEADER)
        if(ELIXIR_HAS_DNSSD_HEADER)
            find_library(DNSSD_LIBRARY dns_sd)
            if(DNSSD_LIBRARY)
                target_compile_definitions(${target} PRIVATE ELIXIR_HAS_DNSSD=1)
                target_link_libraries(${target} PRIVATE ${DNSSD_LIBRARY})
                if(WIN32)
                    target_link_libraries(${target} PRIVATE ws2_32)
                endif()
            endif()
        endif()
    endif()
endfunction()

elixir_configure_application(elixir-client)

set_target_properties(elixir-client PROPERTIES
    MACOSX_BUNDLE TRUE
    WIN32_EXECUTABLE TRUE
)

if(ELIXIR_BUILD_PREVIEW)
    # Same application code and resources as elixir-client. Only the entry point differs:
    # it supplies private settings, a process-local credential store and a network guard.
    qt_add_executable(elixir-client-preview
        ${SOURCES}
        tools/preview/PreviewMain.cpp
    )
    elixir_configure_application(elixir-client-preview)
    target_compile_definitions(elixir-client-preview
        PRIVATE ELIXIR_CLIENT_TEST_ENTRY=1)
    set_target_properties(elixir-client-preview PROPERTIES MACOSX_BUNDLE FALSE)
    # The preview's tours press buttons and keys through Qt's own test helpers.
    find_package(Qt6 6.5 REQUIRED COMPONENTS Test)
    target_link_libraries(elixir-client-preview PRIVATE Qt6::Test)
endif()

if(BUILD_TESTING)
    find_package(Qt6 6.5 REQUIRED COMPONENTS Test QuickTest)
    add_library(elixir-client-test-support STATIC
        tests/support/DeterministicScheduler.cpp
        tests/support/DeterministicScheduler.h
        tests/support/ScriptedNetworkAccessManager.cpp
        tests/support/ScriptedNetworkAccessManager.h
    )
    target_include_directories(elixir-client-test-support PUBLIC tests)
    target_link_libraries(elixir-client-test-support PUBLIC Qt6::Core Qt6::Network)

    qt_add_executable(elixir-client-foundation-tests
        tests/TestFoundationTests.cpp
    )
    # The models are built into the test programs from source, as they are into the app.
    qt_add_executable(elixir-client-model-tests
        tests/ModelTests.cpp
        src/backend/KeyedListModel.cpp
        src/backend/LibraryModel.cpp
    )
    qt_add_executable(elixir-client-qml-tests
        tests/QmlTestRunner.cpp
        src/backend/KeyedListModel.cpp
        src/backend/LibraryModel.cpp
        resources/qml.qrc
    )
    qt_add_executable(elixir-auth-tests
        tests/AuthTransportTests.cpp
    )
    qt_add_executable(elixir-client-ticket-tests
        tests/RequestTicketTests.cpp
        tests/support/LocalHttpServer.h
    )
    # The player's controller is built into its tests from source, as it is into the app.
    qt_add_executable(elixir-client-player-tests
        tests/PlayerControllerTests.cpp
        tests/support/LocalHttpServer.h
        src/backend/PlayerController.cpp
    )
    qt_add_executable(elixir-auth-real-server-tests
        tests/RealServerAuthTests.cpp
    )
    # Explicit protected-fixture child only; not a credential-bearing CTest.
    qt_add_executable(elixir-marketplace-real-server-tests
        tests/RealServerMarketplaceTests.cpp
        resources/qml.qrc
    )
    # Same production main/models/resources; only the entry point and explicit
    # credential/log dependencies differ. Live credentials arrive via stdin.
    qt_add_executable(elixir-marketplace-full-app-tests
        ${SOURCES}
        tests/FullApplicationMarketplaceTests.cpp
    )
    elixir_configure_application(elixir-marketplace-full-app-tests)
    target_compile_definitions(elixir-marketplace-full-app-tests
        PRIVATE ELIXIR_CLIENT_TEST_ENTRY=1)
    target_link_libraries(elixir-marketplace-full-app-tests PRIVATE Qt6::Test)
    qt_add_executable(elixir-client-live-tests
        tests/LiveClientTests.cpp
        tests/support/PictureHttpServer.h
    )
    qt_add_executable(elixir-client-live-real-server-tests
        tests/RealServerLiveTests.cpp
    )
    qt_add_executable(elixir-client-live-player-tests
        tests/LivePlayerTests.cpp
    )
    qt_add_executable(elixir-client-live-playback-real-server-tests
        tests/RealServerLivePlaybackTests.cpp
    )
    target_include_directories(elixir-client-model-tests PRIVATE src)
    target_include_directories(elixir-client-qml-tests PRIVATE src)
    target_link_libraries(
        elixir-client-model-tests
        PRIVATE Qt6::Test Qt6::Core Qt6::Gui Qt6::Qml)
    target_include_directories(elixir-auth-tests PRIVATE src)
    target_include_directories(elixir-auth-real-server-tests PRIVATE src)
    target_link_libraries(
        elixir-client-foundation-tests
        PRIVATE elixir-client-test-support Qt6::Test Qt6::Network)
    target_link_libraries(
        elixir-client-qml-tests
        PRIVATE Qt6::QuickTest Qt6::Quick Qt6::Qml Qt6::QuickControls2)
    target_compile_definitions(
        elixir-client-qml-tests
        PRIVATE QUICK_TEST_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}/tests/qml")
    target_link_libraries(elixir-auth-tests PRIVATE elixir-client-auth Qt6::Test Qt6::Network)
    target_include_directories(elixir-client-ticket-tests PRIVATE src tests)
    target_link_libraries(elixir-client-ticket-tests PRIVATE elixir-client-auth Qt6::Test Qt6::Network Qt6::Qml)
    target_include_directories(elixir-client-player-tests PRIVATE src tests)
    target_link_libraries(elixir-client-player-tests PRIVATE elixir-client-auth Qt6::Test Qt6::Network)
    target_link_libraries(
        elixir-auth-real-server-tests
        PRIVATE elixir-client-auth Qt6::Test Qt6::Network)
    target_link_libraries(
        elixir-marketplace-real-server-tests
        PRIVATE elixir-client-auth Qt6::Test Qt6::Gui Qt6::Quick Qt6::Qml Qt6::QuickControls2)
    target_link_libraries(
        elixir-client-live-tests
        PRIVATE elixir-client-live elixir-client-test-support Qt6::Test Qt6::Network
                Qt6::Gui Qt6::Quick)
    target_link_libraries(
        elixir-client-live-real-server-tests
        PRIVATE elixir-client-live Qt6::Test Qt6::Network)
    target_link_libraries(
        elixir-client-live-player-tests
        PRIVATE elixir-client-live-player elixir-client-test-support
                Qt6::Test Qt6::Network)
    target_link_libraries(
        elixir-client-live-playback-real-server-tests
        PRIVATE elixir-client-live-player Qt6::Test Qt6::Gui Qt6::Qml
                Qt6::Quick Qt6::Network)
    set_target_properties(
        elixir-client-foundation-tests
        elixir-client-model-tests
        elixir-client-ticket-tests
        elixir-client-player-tests
        elixir-client-qml-tests
        elixir-auth-tests
        elixir-auth-real-server-tests
        elixir-marketplace-real-server-tests
        elixir-marketplace-full-app-tests
        elixir-client-live-tests
        elixir-client-live-real-server-tests
        elixir-client-live-player-tests
        elixir-client-live-playback-real-server-tests
        PROPERTIES MACOSX_BUNDLE FALSE)
    if(CMAKE_CXX_COMPILER_ID MATCHES "Clang|GNU")
        target_compile_options(
            elixir-client-test-support
            PRIVATE -Wall -Wextra -Wpedantic -Wconversion -Wsign-conversion)
    endif()

    add_test(NAME c10-foundation COMMAND elixir-client-foundation-tests)
    add_test(NAME c10-qml COMMAND elixir-client-qml-tests)
    add_test(NAME keyed-models COMMAND elixir-client-model-tests)
    set_tests_properties(keyed-models PROPERTIES TIMEOUT 60 LABELS "client;foundation")
    # No rebuilt page asks Array.isArray of anything: it is false for the lists the client hands out.
    add_test(NAME glasshouse-takes-the-clients-lists
        COMMAND ${CMAKE_COMMAND} -DROOT=${CMAKE_CURRENT_SOURCE_DIR}/src/qml/glasshouse
                -P ${CMAKE_CURRENT_SOURCE_DIR}/tests/ClientListsCheck.cmake)
    set_tests_properties(glasshouse-takes-the-clients-lists PROPERTIES TIMEOUT 30 LABELS "client;foundation")
    add_test(NAME request-tickets COMMAND elixir-client-ticket-tests)
    set_tests_properties(request-tickets PROPERTIES TIMEOUT 60 LABELS "client;auth")
    add_test(NAME player-controller COMMAND elixir-client-player-tests)
    set_tests_properties(player-controller PROPERTIES TIMEOUT 60 LABELS "client;player")
    add_test(NAME a13-auth-transport COMMAND elixir-auth-tests)
    add_test(NAME marketplace-full-app-offline
        COMMAND elixir-marketplace-full-app-tests --offline)
    set_tests_properties(marketplace-full-app-offline PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software"
        TIMEOUT 30)
    # The same real app, started with the new look already chosen: one frame is built, not two.
    add_test(NAME full-app-starts-in-the-new-look
        COMMAND elixir-marketplace-full-app-tests --offline-new-look)
    set_tests_properties(full-app-starts-in-the-new-look PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software"
        TIMEOUT 30 LABELS "client")
    add_test(NAME c11-live-client COMMAND elixir-client-live-tests)
    # Its pictures' tests start a QGuiApplication: no window, as for the other GUI tests.
    set_tests_properties(c11-live-client PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
    add_test(NAME c20-live-player COMMAND elixir-client-live-player-tests)
    add_test(
        NAME c22-live-recovery
        COMMAND elixir-client-live-player-tests
            c22RecoveryApiBuildsStrictRefreshAndManualFailoverRequests
            c22ControllerRefreshesThenFailsOverWithoutDuplicateActions
            c22ManualSourceSwitchRotatesPlaybackExactlyOnce
            c22HealthyLeaseRenewalDoesNotReloadPlayback
            c22ExpectedEndAndExhaustionDoNotEnterRetryLoops
            c22RefreshFailureResyncsRevisionBeforeAutomaticFailover
            c22DeliveryModeEscalationResetsPerRouteRecoveryState
            c22ReconnectPolicyIsBoundedAndCancellationStopsReloads
            c22AdvancingPlaybackSuppressesStaleBufferingSignals
            c22MpvLifecycleEventsOwnTransportRecovery
            lpi2AccountRequiredDoesNotRetryOrFailOver
            c22RouteExitDiscardsDelayedRecoveryReplyAndToken
            anUnknownAnswerToAHeartbeatTakesTheNetworkRoad
            anUnknownAnswerToARenewalReplaysTheStartAsBefore
            anUnknownAnswerToAMoveToAnotherPictureReplaysTheStart)
    add_test(
        NAME c30-live-player
        COMMAND elixir-client-live-player-tests
            c30SourcesTrackPreferencesAndDvrBoundsAreStrict)
    add_test(
        NAME c12-live-qml
        COMMAND elixir-client-qml-tests
            LiveBrowse::test_loading_empty_and_unavailable_states
            LiveBrowse::test_unavailable_provider_retries_until_catalogs_become_ready
            LiveBrowse::test_single_provider_keeps_provider_navigation_hidden
            LiveBrowse::test_multi_provider_navigation_scopes_and_restores_catalogs
            LiveBrowse::test_failed_provider_does_not_hide_ready_provider
            LiveBrowse::test_partial_stale_and_error_notice_states
            LiveBrowse::test_account_required_states_use_native_connect_and_reconnect_copy
            LiveBrowse::test_event_card_keyboard_accessibility_and_long_text
            LiveBrowse::test_unknown_channel_status_is_not_exposed_as_a_badge
            LiveBrowse::test_live_vpn_policy_is_available_from_toolbar
            LiveBrowse::test_responsive_card_geometry
            LiveBrowse::test_extension_filter_types_render_native_controls
            LiveBrowse::test_malicious_metadata_is_rendered_as_plain_text
            LiveBrowse::test_theme_meets_normal_text_contrast
            LiveBrowse::test_details_loading_error_and_long_metadata
            Extensions::test_ready_live_provider_can_open_live
            Extensions::test_live_provider_startup_is_dynamic_progress_not_needs_setup
            Extensions::test_live_account_actions_target_the_exact_instance
            Extensions::test_bundle_parts_live_on_the_bundle_page_with_uninstall_on_top_level_cards
            Extensions::test_failed_stack_setup_offers_retry)
    add_test(
        NAME c21-live-player-qml
        COMMAND elixir-client-qml-tests
            LivePlayer::test_start_observation_and_track_contract
            LivePlayer::test_dvr_controls_and_route_cleanup_are_live_native
            LivePlayer::test_non_seekable_and_terminal_states_have_no_finite_progress
            LivePlayer::test_terminal_failure_uses_server_message_and_action
            LivePlayer::test_account_required_retries_once_after_matching_setup_completion
            LivePlayer::test_stream_option_is_a_play_command
            LivePlayer::test_compact_controls_stay_inside_view)
    add_test(
        NAME c22-live-recovery-qml
        COMMAND elixir-client-qml-tests
            LivePlayer::test_recovery_countdown_actions_and_compact_geometry
            LivePlayer::test_heartbeat_source_key_rotation_does_not_reapply_tracks)
    add_test(
        NAME c30-live-player-qml
        COMMAND elixir-client-qml-tests
            LivePlayer::test_c30_preferences_source_switch_and_seek_clamp)
    add_test(
        NAME c31-live-admin-qml
        COMMAND elixir-client-qml-tests
            LiveAdmin::test_capability_and_owner_gates_are_exact
            LiveAdmin::test_mutations_require_confirmation_and_preserve_revisions
            LiveAdmin::test_destination_and_key_actions_are_bounded_and_secret_free)
    add_test(
        NAME n12-live-network-qml
        COMMAND elixir-client-qml-tests
            LiveNetworkSettings::test_capability_and_status_gate
            LiveNetworkSettings::test_fallback_visibility_and_cas_mutation
            LiveNetworkSettings::test_profile_scope_and_compact_accessibility)
    add_test(
        NAME marketplace-setup-qml
        COMMAND elixir-client-qml-tests
            -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_MarketplaceSetup.qml")
    add_test(
        NAME marketplace-settings-qml
        COMMAND elixir-client-qml-tests
            -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_MarketplaceSettings.qml")
    add_test(
        NAME marketplace-search-qml
        COMMAND elixir-client-qml-tests
            -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_CommunityMarketplace.qml")
    add_test(
        NAME marketplace-installation-qml
        COMMAND elixir-client-qml-tests
            -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_MarketplaceInstallation.qml")
    add_test(
        NAME marketplace-navigation-qml
        COMMAND elixir-client-qml-tests
            -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_Extensions.qml"
            Extensions::test_community_marketplace_navigation_preserves_owner_scope)
    add_test(
        NAME shared-buttons-qml
        COMMAND elixir-client-qml-tests
            -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_SharedButtons.qml")
    add_test(
        NAME connect-sign-in-qml
        COMMAND elixir-client-qml-tests
            -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_ConnectSignIn.qml")
    set_tests_properties(shared-buttons-qml connect-sign-in-qml PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FATAL_WARNINGS=1"
        TIMEOUT 30
        LABELS "client;qml")
    add_test(
        NAME pages-keep-their-place-qml
        COMMAND elixir-client-qml-tests
            -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_PagesKeepTheirPlace.qml")
    set_tests_properties(pages-keep-their-place-qml PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FATAL_WARNINGS=1"
        TIMEOUT 60
        LABELS "client;qml")
    add_test(
        NAME glasshouse-frame-qml
        COMMAND elixir-client-qml-tests
            -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_GlasshouseFrame.qml")
    # Some forty seconds by itself, so it is given two minutes.
    set_tests_properties(glasshouse-frame-qml PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FATAL_WARNINGS=1"
        TIMEOUT 120
        LABELS "client;qml")
    add_test(
        NAME glasshouse-home-qml
        COMMAND elixir-client-qml-tests
            -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_GlasshouseHome.qml")
    set_tests_properties(glasshouse-home-qml PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FATAL_WARNINGS=1"
        TIMEOUT 60
        LABELS "client;qml")
    add_test(
        NAME glasshouse-episode-names-qml
        COMMAND elixir-client-qml-tests
            -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_GlasshouseEpisodeNames.qml")
    set_tests_properties(glasshouse-episode-names-qml PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FATAL_WARNINGS=1"
        TIMEOUT 60
        LABELS "client;qml")
    # The Add-ons page and one add-on's page: their stand-in client, words, stores, parts and
    # pages, one file each, so a failure names its file. c10-qml runs them too.
    foreach(addons_test IN ITEMS
        AddonsStandIn
        GlasshouseAddonsText
        GlasshouseAddonsStore
        GlasshouseAddonStore
        GlasshouseKeysStore
        GlasshouseAddonsParts
        GlasshouseAddons
        GlasshouseAddonParts
        GlasshouseAddonPage)
        string(REGEX REPLACE "([a-z])([A-Z])" "\\1-\\2" addons_test_name "${addons_test}")
        string(TOLOWER "${addons_test_name}" addons_test_name)
        add_test(
            NAME ${addons_test_name}-qml
            COMMAND elixir-client-qml-tests
                -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_${addons_test}.qml")
        set_tests_properties(${addons_test_name}-qml PROPERTIES
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FATAL_WARNINGS=1"
            TIMEOUT 120
            LABELS "client;qml;addons")
    endforeach()
    # The add-on store's page, the install sheet, the store's rows in Settings, the download apps'
    # rows and the first start: their words, stores, parts and pages, one file each, so a failure
    # names its file. Each is given the limit after its name, some five times its run time or
    # more. c10-qml runs them too.
    foreach(store_test IN ITEMS
        GlasshouseStoreText:30
        GlasshouseStorePageStore:30
        GlasshouseInstallStore:60
        GlasshouseStoreSettingsStore:30
        GlasshouseSettingsDownloadApps:30
        GlasshouseStoreParts:30
        GlasshouseStore:30
        GlasshouseInstallSheet:60
        GlasshouseSettingsStoreRows:60
        GlasshouseFirstStart:60)
        string(REPLACE ":" ";" store_test_parts "${store_test}")
        list(GET store_test_parts 0 store_test_file)
        list(GET store_test_parts 1 store_test_limit)
        string(REGEX REPLACE "([a-z])([A-Z])" "\\1-\\2" store_test_name "${store_test_file}")
        string(TOLOWER "${store_test_name}" store_test_name)
        add_test(
            NAME ${store_test_name}-qml
            COMMAND elixir-client-qml-tests
                -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_${store_test_file}.qml")
        set_tests_properties(${store_test_name}-qml PROPERTIES
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FATAL_WARNINGS=1"
            TIMEOUT ${store_test_limit}
            LABELS "client;qml;addons")
    endforeach()
    # Live TV, one programme, the Live player and Live TV set-up: their stand-ins, words, stores,
    # parts and pages, one file each, so a failure names its file. Each is given the limit after
    # its name, some five times its run time or more. c10-qml runs them too.
    foreach(live_test IN ITEMS
        LiveBrowseStandIn:30
        GlasshouseLiveText:30
        GlasshouseLiveStore:120
        GlasshouseProgrammeStore:60
        GlasshouseLiveParts:60
        GlasshouseLive:120
        GlasshouseProgramme:60
        LivePlayerStandIn:30
        GlasshouseLivePlayerText:30
        GlasshouseLivePlayerStore:120
        GlasshouseLivePlayer:120
        LiveSetupStandIn:30
        GlasshouseLiveSetupText:30
        GlasshouseLiveSetupStore:30
        GlasshouseLiveSetupKeeper:30
        GlasshouseLiveSetupParts:300
        GlasshouseLiveSetupProtectParts:60
        GlasshouseLiveSetup:120)
        string(REPLACE ":" ";" live_test_parts "${live_test}")
        list(GET live_test_parts 0 live_test_file)
        list(GET live_test_parts 1 live_test_limit)
        string(REGEX REPLACE "([a-z])([A-Z])" "\\1-\\2" live_test_name "${live_test_file}")
        string(TOLOWER "${live_test_name}" live_test_name)
        add_test(
            NAME ${live_test_name}-qml
            COMMAND elixir-client-qml-tests
                -input "${CMAKE_CURRENT_SOURCE_DIR}/tests/qml/tst_${live_test_file}.qml")
        set_tests_properties(${live_test_name}-qml PROPERTIES
            ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FATAL_WARNINGS=1"
            TIMEOUT ${live_test_limit}
            LABELS "client;qml;live")
    endforeach()
    add_test(
        NAME marketplace-packaged-native-qml
        COMMAND elixir-marketplace-real-server-tests packaged_views_have_no_authority_without_login)
    add_test(
        NAME marketplace-visual-item-native-qml
        COMMAND elixir-marketplace-real-server-tests visual_lookup_does_not_depend_on_qobject_ownership)
    add_test(
        NAME marketplace-keyboard-native-qml
        COMMAND elixir-marketplace-real-server-tests keyboard_input_replaces_existing_text)
    set_tests_properties(marketplace-setup-qml marketplace-settings-qml marketplace-search-qml marketplace-installation-qml marketplace-navigation-qml marketplace-packaged-native-qml marketplace-visual-item-native-qml marketplace-keyboard-native-qml PROPERTIES
        TIMEOUT 30
        LABELS "client;marketplace;qml"
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software;QT_FATAL_WARNINGS=1")
    set_tests_properties(
        c10-foundation
        c10-qml
        a13-auth-transport
        c11-live-client
        c12-live-qml
        c21-live-player-qml
        c22-live-recovery
        c22-live-recovery-qml
        c30-live-player
        c30-live-player-qml
        c31-live-admin-qml
        n12-live-network-qml
        PROPERTIES TIMEOUT 30)
    # c10-qml runs every QML test file in one go. That takes longer than the 30 seconds the
    # other tests are given, which went unnoticed while it stopped early on a QML warning. The
    # rebuilt Settings screen added some twenty files to it, the add-on pages nine more and the
    # add-on store, the install sheet and the first start ten more; it took some ten minutes then,
    # so it is given thirty.
    set_tests_properties(c10-qml PROPERTIES TIMEOUT 1800)
    # The sign-in tests wait out several time limits on purpose (a renewal, a log-out that gets
    # no answer). With the add-on store's calls they took some 84 seconds, so they are given four
    # minutes.
    set_tests_properties(a13-auth-transport PROPERTIES TIMEOUT 240)
    set_tests_properties(
        c10-qml
        c12-live-qml
        c21-live-player-qml
        c22-live-recovery-qml
        c30-live-player-qml
        c31-live-admin-qml
        PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QSG_RHI_BACKEND=software;QT_FATAL_WARNINGS=1")
    set_tests_properties(c10-foundation c10-qml PROPERTIES LABELS "client;foundation")
    set_tests_properties(a13-auth-transport PROPERTIES LABELS "client;auth")
    set_tests_properties(c11-live-client PROPERTIES LABELS "client;live")
    set_tests_properties(c12-live-qml PROPERTIES LABELS "client;live;qml")
    set_tests_properties(c21-live-player-qml PROPERTIES LABELS "client;live;qml;player")
    set_tests_properties(c22-live-recovery PROPERTIES LABELS "client;live;player;recovery")
    set_tests_properties(c22-live-recovery-qml PROPERTIES LABELS "client;live;qml;player;recovery")
    # The same real app with no look stored: the app's own default is the new look.
    add_test(NAME full-app-default-look-is-the-new-look
        COMMAND elixir-marketplace-full-app-tests --offline-default-look)
    set_tests_properties(full-app-default-look-is-the-new-look PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software"
        TIMEOUT 30 LABELS "client")
    set_tests_properties(c30-live-player PROPERTIES LABELS "client;live;player;advanced")
    set_tests_properties(c30-live-player-qml PROPERTIES LABELS "client;live;qml;player;advanced")
    set_tests_properties(c31-live-admin-qml PROPERTIES LABELS "client;live;qml;admin")

    if(ELIXIR_ENABLE_CLIENT_COVERAGE)
        if(NOT CMAKE_CXX_COMPILER_ID MATCHES "Clang")
            message(FATAL_ERROR "ELIXIR_ENABLE_CLIENT_COVERAGE currently requires Clang/AppleClang")
        endif()
        find_program(LLVM_PROFDATA_EXECUTABLE NAMES llvm-profdata REQUIRED)
        find_program(LLVM_COV_EXECUTABLE NAMES llvm-cov REQUIRED)
        foreach(coverage_target IN ITEMS
            elixir-client-auth
            elixir-client-live
            elixir-client-test-support
            elixir-client-foundation-tests
            elixir-auth-tests
            elixir-client-live-tests)
            target_compile_options(
                ${coverage_target}
                PRIVATE -fprofile-instr-generate -fcoverage-mapping)
            target_link_options(${coverage_target} PRIVATE -fprofile-instr-generate)
        endforeach()
        add_custom_target(elixir-client-coverage
            COMMAND "${CMAKE_COMMAND}"
                "-DCTEST_COMMAND=${CMAKE_CTEST_COMMAND}"
                "-DCMAKE_COMMAND=${CMAKE_COMMAND}"
                "-DBUILD_DIR=${CMAKE_BINARY_DIR}"
                "-DPROFILE_DIR=${CMAKE_BINARY_DIR}/coverage"
                "-DLLVM_PROFDATA=${LLVM_PROFDATA_EXECUTABLE}"
                "-DLLVM_COV=${LLVM_COV_EXECUTABLE}"
                "-DCOVERAGE_BINARIES=$<TARGET_FILE:elixir-client-foundation-tests>|$<TARGET_FILE:elixir-auth-tests>|$<TARGET_FILE:elixir-client-live-tests>"
                -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/RunCoverage.cmake"
            DEPENDS
                elixir-client-foundation-tests
                elixir-client-qml-tests
                elixir-auth-tests
                elixir-client-live-tests
            USES_TERMINAL
            VERBATIM)
    endif()
endif()
