/*
 * Copyright © 2016-2026 The Thingsboard Authors
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

/*
 * Local Angular development proxy.
 * TB_BACKEND_URL is supplied by ui.ps1 and is never exposed to browser code.
 */

const backendUrl = new URL(process.env.TB_BACKEND_URL || 'http://host.docker.internal:9090');
const httpTarget = backendUrl.origin;
const wsTarget = new URL(httpTarget);
wsTarget.protocol = backendUrl.protocol === 'https:' ? 'wss:' : 'ws:';

const httpProxy = {
  target: httpTarget,
  secure: false,
  changeOrigin: true
};

module.exports = {
  '/api/ws': {
    ...httpProxy,
    target: wsTarget.origin,
    ws: true
  },
  '/api': httpProxy,
  '/static/rulenode': httpProxy,
  '/static/widgets': httpProxy,
  '/oauth2': httpProxy,
  '/login/oauth2': httpProxy
};
