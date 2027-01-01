@repair-main-ab17ec71
Feature: make ci passes on a host with no running PostgreSQL

  Scenario: The gate brings its own server and reuses one that is already running
    Given repair-main-ab17ec71: a stand-in mix that records the PostgreSQL server it reaches
    And repair-main-ab17ec71: nothing answers on the configured PostgreSQL port
    When repair-main-ab17ec71: I run make ci
    Then repair-main-ab17ec71: make ci succeeds
    And repair-main-ab17ec71: the gate ran mix compile, ecto.create, ci and ecto.rollback in that order
    And repair-main-ab17ec71: the database commands reached one UTF8 server as the postgres role
    And repair-main-ab17ec71: that server is stopped and its data folder is removed
    When repair-main-ab17ec71: I run make ci against a PostgreSQL server I started myself
    Then repair-main-ab17ec71: make ci succeeds
    And repair-main-ab17ec71: the database commands used my server and it is still running

  Scenario: A failing gate step fails the run and leaves no server behind
    Given repair-main-ab17ec71: a stand-in mix that records the PostgreSQL server it reaches
    And repair-main-ab17ec71: nothing answers on the configured PostgreSQL port
    And repair-main-ab17ec71: the mix ci command fails
    When repair-main-ab17ec71: I run make ci
    Then repair-main-ab17ec71: make ci fails
    And repair-main-ab17ec71: the database commands reached one UTF8 server as the postgres role
    And repair-main-ab17ec71: that server is stopped and its data folder is removed

  Scenario: Killing the gate leaves no server behind
    Given repair-main-ab17ec71: a stand-in mix that records the PostgreSQL server it reaches
    And repair-main-ab17ec71: nothing answers on the configured PostgreSQL port
    And repair-main-ab17ec71: the mix ci command keeps running
    When repair-main-ab17ec71: the process group of make ci is killed with SIGKILL while mix ci is running
    Then repair-main-ab17ec71: mix ci had reached a running server before the kill
    And repair-main-ab17ec71: that server is stopped and its data folder is removed
