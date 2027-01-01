import { Controller } from "stimulus";

export default class extends Controller {
  static targets = ["reportType", "checkbox", "label"];

  handleSelectChange() {
    this.reportTypeTarget.value == "csv" ? this.disableField() : this.enableField();
  }

  disableField() {
    this.checkboxTargets.forEach((checkbox) => {
      checkbox.checked = false;
      checkbox.disabled = true;
    });
    this.labelTargets.forEach((label) => {
      label.classList.add("disabled");
    });
  }

  enableField() {
    this.checkboxTargets.forEach((checkbox) => {
      checkbox.checked = true;
      checkbox.disabled = false;
    });
    this.labelTargets.forEach((label) => {
      label.classList.remove("disabled");
    });
  }
}
