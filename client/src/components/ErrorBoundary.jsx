import React from "react";

export default class ErrorBoundary extends React.Component {
  state = { failed: false };

  static getDerivedStateFromError() {
    return { failed: true };
  }

  componentDidCatch(error, info) {
    // Rendering failures have no API request ID; diagnostics stay in the console.
    console.error("Warehouse rendering error", error, info.componentStack);
  }

  render() {
    if (this.state.failed) {
      return (
        <main className="render-error" role="alert">
          <h1>We couldn’t display the warehouse</h1>
          <p>
            Reload the page to try again. If this keeps happening, contact the
            person maintaining the application.
          </p>
          <button
            className="primary-button"
            onClick={() => window.location.reload()}
          >
            Reload page
          </button>
        </main>
      );
    }
    return this.props.children;
  }
}
