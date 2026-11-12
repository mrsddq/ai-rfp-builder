import React from "react";
import { NavLink } from "react-router-dom";

const Sidebar = () => {
  const menuItems = [
    {
      label: "Dashboard",
      icon: "dashboard",
      path: "/",
    },
    {
      label: "Knowledge Corpus",
      icon: "import_contacts",
      path: "/knowledge-corpus",
    },
    {
      label: "Templates",
      icon: "auto_awesome_mosaic",
      path: "/templates",
    },
    {
      label: "AI Review",
      icon: "policy",
      path: "/ai-review"
    }
  ];

  const bottomMenuItems = [
    {
      label: "Help & Support",
      icon: "help",
      path: "/help",
    },
    {
      label: "Settings",
      icon: "settings",
      path: "/settings",
    },
  ];

  return (
    <aside className="app-sidebar ux4g-h-screen ux4g-bg-neutral-stronger ux4g-d-flex ux4g-flex-col ux4g-jc-between">
      <div className="sidebar-top">
        {/* Logo */}
        <div className="logo-container">
          <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-s ux4g-p-m">
            <span className="material-symbols-outlined ux4g-bg-primary-strong ux4g-p-xs ux4g-radius-m">
              gpp_good
            </span>

            <div className="ux4g-d-flex ux4g-flex-col">
              <div className="ux4g-fs-12 ux4g-fw-semibold">
                Central Procurement
              </div>

              <div className="ux4g-fs-11 ux4g-fw-regular ux4g-text-neutral-tertiary">
                Repository
              </div>
            </div>
          </div>
        </div>

        {/* Main Menu */}
        <div className="menu-container ux4g-p-xs">
          <div className="ux4g-fs-11 ux4g-fw-semibold ux4g-text-neutral-secondary ux4g-mb-xs">
            MAIN MENU
          </div>

          <ul className="ux4g-fs-12 ">
            {menuItems.map((item) => (
              <li key={item.path}>
                <NavLink
                  to={item.path}
                  end={item.path === "/"}
                  className={({ isActive }) =>
                    `ux4g-d-flex ux4g-ai-center ux4g-inline-gap-s ux4g-cursor-pointer ux4g-p-xs ux4g-text-white ${
                      isActive
                        ? "ux4g-bg-primary-strong ux4g-radius-s"
                        : ""
                    }`
                  }
                >
                  <span className="material-symbols-outlined ux4g-fs-18">
                    {item.icon}
                  </span>

                  {item.label}
                </NavLink>
              </li>
            ))}
          </ul>
        </div>
      </div>

      {/* Bottom Menu */}
      <div className="sidebar-bottom">
        <ul className="ux4g-fs-12 ux4g-my-s">
          {bottomMenuItems.map((item) => (
            <li key={item.path}>
              <NavLink
                to={item.path}
                className={({ isActive }) =>
                  `ux4g-d-flex ux4g-ai-center ux4g-inline-gap-s ux4g-cursor-pointer ux4g-p-xs ux4g-text-white ${
                    isActive
                      ? "ux4g-bg-primary-strong ux4g-radius-s"
                      : ""
                  }`
                }
              >
                <span className="material-symbols-outlined ux4g-fs-18">
                  {item.icon}
                </span>

                {item.label}
              </NavLink>
            </li>
          ))}

          {/* Sign Out */}
          <li className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-s ux4g-cursor-pointer ux4g-p-xs ux4g-text-error-default">
            <span className="material-symbols-outlined ux4g-fs-18">
              logout
            </span>
            Sign Out
          </li>
        </ul>

        {/* User */}
        <div className="user-container">
          <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-s ux4g-p-m">
            <span className="ux4g-bg-primary-strong ux4g-p-xs ux4g-radius-full">
              AS
            </span>

            <div className="ux4g-d-flex ux4g-flex-col">
              <div className="ux4g-fs-12 ux4g-fw-semibold">
                Avinash Singh
              </div>

              <div className="ux4g-fs-11 ux4g-fw-regular ux4g-text-neutral-tertiary">
                Procurement Officer
              </div>
            </div>
          </div>
        </div>
      </div>
    </aside>
  );
};

export default Sidebar;