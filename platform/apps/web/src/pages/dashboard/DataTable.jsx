import React from "react";

const DataTable = () => {
  return (
    <div className="ux4g-table-responsive ux4g-table-rounded">
      <table className="ux4g-table ux4g-table-zebra-rows ux4g-table-interactive">
        <thead>
          <tr>
            <th>TND No.</th>
            <th>Name</th>
            <th>Type</th>
            <th>Date & Time</th>
            <th>Drafter</th>
            <th>Status</th>
            <th>Action</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>TND-2026-0024</td>
            <td>Supply of Medical Equipment </td>
            <td>RFP</td>
            <td>Today, 12:30</td>
            <td>S. Venkat</td>
            <td>
              <span className="ux4g-tag-tonal-error">Incomplete</span>
            </td>
            <td>
              <a href="#" className="ux4g-text-link-sm">
                View
              </a>
            </td>
          </tr>
          <tr>
            <td>TND-2026-0024</td>
            <td>Supply of Medical Equipment </td>
            <td>RFP</td>
            <td>Today, 12:30</td>
            <td>S. Venkat</td>
            <td>
              <span className="ux4g-tag-tonal-error">Incomplete</span>
            </td>
            <td>
              <a href="#" className="ux4g-text-link-sm">
                View
              </a>
            </td>
          </tr>
          <tr>
            <td>TND-2026-0024</td>
            <td>Supply of Medical Equipment </td>
            <td>RFP</td>
            <td>Today, 12:30</td>
            <td>S. Venkat</td>
            <td>
              <span className="ux4g-tag-tonal-error">Incomplete</span>
            </td>
            <td>
              <a href="#" className="ux4g-text-link-sm">
                View
              </a>
            </td>
          </tr>
          <tr>
            <td>TND-2026-0024</td>
            <td>Supply of Medical Equipment </td>
            <td>RFP</td>
            <td>Today, 12:30</td>
            <td>S. Venkat</td>
            <td>
              <span className="ux4g-tag-tonal-error">Incomplete</span>
            </td>
            <td>
              <a href="#" className="ux4g-text-link-sm">
                View
              </a>
            </td>
          </tr>
          <tr>
            <td>TND-2026-0024</td>
            <td>Supply of Medical Equipment </td>
            <td>RFP</td>
            <td>Today, 12:30</td>
            <td>S. Venkat</td>
            <td>
              <span className="ux4g-tag-tonal-error">Incomplete</span>
            </td>
            <td>
              <a href="#" className="ux4g-text-link-sm">
                View
              </a>
            </td>
          </tr>
        </tbody>
      </table>
      <nav
        aria-label="Pagination"
        className="ux4g-pagination-wrapper ux4g-jc-between"
      >
        <div className="ux4g-pagination">
          <button
            aria-label="Previous page"
            className="ux4g-page-nav prev ux4g-icon-outlined"
            disabled
          >
            chevron_left
          </button>
          <button aria-current="page" className="ux4g-page-number active">
            1
          </button>
          <button aria-label="Page 2" className="ux4g-page-number">
            2
          </button>
          <button aria-label="Page 3" className="ux4g-page-number">
            3
          </button>
          <span className="ux4g-page-number ux4g-page-number-more">...</span>
          <button aria-label="Page 10" className="ux4g-page-number">
            10
          </button>
          <button
            aria-label="Next page"
            className="ux4g-page-nav next ux4g-icon-outlined"
          >
            chevron_right
          </button>
        </div>
        <div className="ux4g-page-size ux4g-pr-s">
          <span>Showing</span>
          <div className="ux4g-page-size-select-wrapper has-value">
            <select aria-label="Items per page" defaultValue="10">
              <option value="10">10</option>
              <option value="20">20</option>
              <option value="50">50</option>
            </select>
            <i aria-hidden="true" className="ux4g-icon-outlined">
              keyboard_arrow_down
            </i>
          </div>
          <span>of 150 items</span>
        </div>
      </nav>
    </div>
  );
};

export default DataTable;
