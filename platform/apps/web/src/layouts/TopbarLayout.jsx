import React from "react";
import AppTopbar from "../components/common/AppTopbar";
import { Outlet } from "react-router-dom";

const TopbarLayout = () => {
  return (
    <section className="topbar-layout">
      <AppTopbar />
      <main className="main-content">
        <Outlet />
      </main>
    </section>
  );
};

export default TopbarLayout;