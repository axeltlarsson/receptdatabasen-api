const { createProxyMiddleware } = require('http-proxy-middleware');

module.exports = (app) => {
  app.use(createProxyMiddleware({
    target: 'http://localhost:8081',
    pathFilter: ['/rest', '/images', '/export_to_list'],
  }));
};
