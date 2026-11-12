import React from "react";
import Sidebar from "../components/common/Sidebar";
import AppTopbar from "../components/common/AppTopbar";
import { Outlet } from "react-router-dom";

const AppLayout = () => {
  return (
    <section className="parent-container ux4g-d-flex">
      <Sidebar />
      <section className="main-content">
        <AppTopbar />
        <Outlet />
      </section>
    </section>
  );
};

export default AppLayout;
