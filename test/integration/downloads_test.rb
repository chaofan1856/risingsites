require "test_helper"

class DownloadsTest < ActionDispatch::IntegrationTest
  setup do
    build_world
    # Downloads need an account.
    User.create!(email: "csv@example.com", password: "correct horse")
    post "/login", params: { email: "csv@example.com", password: "correct horse" }, headers: { "Sec-Fetch-Site" => "same-origin" }
  end

  def csv_rows = response.body.delete_prefix("﻿").split("\r\n").map { |l| l.split(",") }

  test "board CSV has a header and one row per listed site" do
    get "/top.csv"
    assert_response :success
    assert_equal "text/csv; charset=utf-8", response.media_type + "; charset=" + response.charset
    assert_match(/attachment; filename="risingsites-top-2026-11.csv"/, response.headers["Content-Disposition"])
    assert response.body.start_with?("﻿"), "starts with a BOM for Excel"
    rows = csv_rows
    assert_equal "data_month", rows[0][0]
    domains = rows.drop(1).map { |r| r[2] }
    assert_equal "github.com", domains.first
    assert_equal Site.visible.count, domains.size
    assert_not_includes domains, "adult.example"
  end

  test "filters carry into the CSV" do
    get "/top.csv?category=ai"
    assert_equal ["fresh-tool.ai"], csv_rows.drop(1).map { |r| r[2] }
  end

  test "the top board CSV stops at 100" do
    100.times { |i| make_site("extra#{i}.example", name: "Extra #{i}", category: "media", base_rank: 10_000 + i) }
    get "/top.csv"
    assert_equal 100, csv_rows.size - 1
  end

  test "country, monthly and history CSVs" do
    get "/countries/jp.csv"
    assert_equal 22, csv_rows.size - 1
    get "/monthly/2026-11.csv"
    assert_response :success
    assert_equal "list", csv_rows[0][1]
    get "/sites/github.com/history.csv"
    assert_equal %w[2026-09 2026-10 2026-11], csv_rows.drop(1).map(&:first)
    get "/sites/adult.example/history.csv"
    assert_response :not_found
  end

  test "cells that look like spreadsheet formulas are defused" do
    assert_equal "'=HYPERLINK(1)", SitesCsv.cell("=HYPERLINK(1)")
    assert_equal %("a, ""b"""), SitesCsv.cell(%(a, "b"))
    assert_equal "-0.5", SitesCsv.cell(-0.5), "numbers are left alone"
  end
end
