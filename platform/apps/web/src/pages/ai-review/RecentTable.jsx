import React from "react";
import { Link } from "react-router-dom";

const tendersData = [
  {
    id: 1,
    name: "Supply of Medical Equipment",
    type: "RFP",
    process: {
      label: "Incomplete",
      className: "ux4g-tag-tonal-warning",
    },
    compliance: "-",
    date: "2 mo.",
  },
  {
    id: 2,
    name: "Health Department Equipments",
    type: "RFQ",
    process: {
      label: "AI Review",
      className: "ux4g-tag-tonal-primary",
    },
    compliance: "80%",
    date: "2 mo.",
  },
  {
    id: 3,
    name: "Road Infrastructure Project",
    type: "RFP",
    process: {
      label: "Incomplete",
      className: "ux4g-tag-tonal-warning",
    },
    compliance: "-",
    date: "1 mo.",
  },
  {
    id: 4,
    name: "IT Hardware Procurement",
    type: "RFQ",
    process: {
      label: "AI Review",
      className: "ux4g-tag-tonal-primary",
    },
    compliance: "92%",
    date: "3 wk.",
  },
];

const RecentTable = () => {
  return (
    <div className="ux4g-table-responsive ux4g-table-rounded">
      <table
        aria-labelledby="recently-reviewed-heading"
        className="ux4g-table ux4g-table-zebra-rows ux4g-table-interactive"
      >
        <thead>
          <tr>
            <th>Name</th>
            <th>Type</th>
            <th>Process</th>
            <th>Compliance</th>
            <th>Date</th>
            <th>Action</th>
          </tr>
        </thead>

        <tbody>
          {tendersData.map((tender) => (
            <tr key={tender.id}>
              <td>{tender.name}</td>
              <td>{tender.type}</td>
              <td>
                <span className={tender.process.className}>
                  {tender.process.label}
                </span>
              </td>
              <td>{tender.compliance}</td>
              <td>{tender.date}</td>
              <td>
                <Link to="/ai-review/new" className="ux4g-text-link-sm">
                  View
                </Link>
              </td>
            </tr>
          ))}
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

export default RecentTable;
