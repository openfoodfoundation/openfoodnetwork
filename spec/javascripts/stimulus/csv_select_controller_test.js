/**
 * @jest-environment jsdom
 */

import { Application } from "stimulus";
import csvSelectController from "../../../app/webpacker/controllers/csv_select_controller";

describe("CsvSelectController", () => {
  beforeAll(() => {
    const application = Application.start();
    application.register("csv-select", csvSelectController);
  });

  beforeEach(() => {
    document.body.innerHTML = `
      <div data-controller="csv-select">
        <select id="report_format" data-csv-select-target="reportType" data-action="change->csv-select#handleSelectChange">
          <option value="">On screen</option>
          <option value="pdf">PDF</option>
          <option value="xlsx">Spreadsheet</option>
          <option value="csv">CSV</option>
        </select>
        <span>
          <input type="checkbox" id="display_header_row" data-csv-select-target="checkbox">
          <label for="display_header_row" data-csv-select-target="label">Header Row</label>
        </span>
        <span>
          <input type="checkbox" id="display_summary_row" checked data-csv-select-target="checkbox">
          <label for="display_summary_row" data-csv-select-target="label">Summary Row</label>
        </span>
      </div>`;
  });

  function selectFormat(value) {
    const reportFormat = document.getElementById("report_format");
    reportFormat.value = value;
    reportFormat.dispatchEvent(new Event("change"));
  }

  it("disables and unchecks the header and summary rows for CSV", () => {
    selectFormat("csv");

    expect(document.getElementById("display_header_row").disabled).toBe(true);
    expect(document.getElementById("display_header_row").checked).toBe(false);
    expect(document.getElementById("display_summary_row").disabled).toBe(true);
    expect(document.getElementById("display_summary_row").checked).toBe(false);
    expect(document.querySelector('label[for="display_header_row"]').classList).toContain(
      "disabled",
    );
    expect(document.querySelector('label[for="display_summary_row"]').classList).toContain(
      "disabled",
    );
  });

  it("enables the header and summary rows for non-CSV formats", () => {
    selectFormat("csv");
    selectFormat("pdf");

    expect(document.getElementById("display_header_row").disabled).toBe(false);
    expect(document.getElementById("display_header_row").checked).toBe(true);
    expect(document.getElementById("display_summary_row").disabled).toBe(false);
    expect(document.getElementById("display_summary_row").checked).toBe(true);
    expect(document.querySelector('label[for="display_header_row"]').classList).not.toContain(
      "disabled",
    );
    expect(document.querySelector('label[for="display_summary_row"]').classList).not.toContain(
      "disabled",
    );
  });
});
