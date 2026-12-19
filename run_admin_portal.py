import os
import sys
import webbrowser
import http.server
import socketserver

PORT = 5050
DIRECTORY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "admin_portal")

class AdminPortalHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=DIRECTORY, **kwargs)

    def end_headers(self):
        # Enable CORS for seamless local testing
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type, Authorization')
        self.send_header('Cache-Control', 'no-store, no-cache, must-revalidate')
        super().end_headers()

def run_server():
    os.chdir(DIRECTORY)
    with socketserver.TCPServer(("", PORT), AdminPortalHandler) as httpd:
        url = f"http://localhost:{PORT}"
        print(f"\n" + "=" * 65)
        print(f"🚀 [StoryNest Admin Web Portal] Server active on port {PORT}")
        print(f"🌐 Access URL: {url}")
        print(f"📁 Serving directory: {DIRECTORY}")
        print("=" * 65 + "\n")
        
        # Auto-launch default browser
        webbrowser.open(url)
        
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print("\nShutting down Admin Web Portal server.")
            httpd.server_close()

if __name__ == "__main__":
    run_server()
