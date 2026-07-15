///
/// Copyright © 2016-2026 The Thingsboard Authors
///
/// Licensed under the Apache License, Version 2.0 (the "License");
/// you may not use this file except in compliance with the License.
/// You may obtain a copy of the License at
///
///     http://www.apache.org/licenses/LICENSE-2.0
///
/// Unless required by applicable law or agreed to in writing, software
/// distributed under the License is distributed on an "AS IS" BASIS,
/// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
/// See the License for the specific language governing permissions and
/// limitations under the License.
///

import { inject, NgModule } from '@angular/core';
import { ActivatedRouteSnapshot, ResolveFn, RouterModule, RouterStateSnapshot, Routes } from '@angular/router';
import { Authority } from '@shared/models/authority.enum';
import { Dashboard } from '@shared/models/dashboard.models';
import { ResourcesService } from '@core/services/resources.service';
import { map, Observable } from 'rxjs';
import { MenuId } from '@core/services/menu.models';
import { DashboardViewComponent } from '@home/components/dashboard-view/dashboard-view.component';

const apiUsageDashboardJson = '/assets/dashboard/api_usage.json';

const apiUsageMetricColor = (metricName: string, fallback: string): string => {
  const name = metricName.toLowerCase();
  if (name.includes('failed')) {
    return '#FF007F';
  }
  if (name.includes('tmp') || name.includes('email') || name.includes('sms') || name.includes('js')) {
    return '#FFAA00';
  }
  if (name.includes('ruleengine')) {
    return '#FF00CC';
  }
  if (name.includes('storage')) {
    return '#9D00FF';
  }
  if (name.includes('alarm')) {
    return '#FF007F';
  }
  if (name.includes('successful') || name.includes('transportdatapoints') || name.includes('tbel')) {
    return '#CCFF00';
  }
  if (name.includes('transportmsg')) {
    return '#00F3FF';
  }
  return fallback;
};

const applyFantikApiUsageTheme = (dashboard: Dashboard): Dashboard => {
  const widgets = dashboard.configuration?.widgets;
  const widgetList = Array.isArray(widgets) ? widgets : Object.values(widgets || {});
  for (const widget of widgetList) {
    const config = widget.config;
    config.backgroundColor = '#0D1118';
    config.color = '#FFFFFF';
    config.titleColor = '#8B94A3';
    config.iconColor = '#FFFFFF';
    if (config.timewindowStyle) {
      config.timewindowStyle.color = '#8B94A3';
    }

    const settings = config.settings;
    if (settings) {
      settings.darkMode = true;
      settings.legendLabelColor = '#8B94A3';
      settings.legendColumnTitleColor = '#8B94A3';
      settings.legendValueColor = '#FFFFFF';
      settings.tooltipLabelColor = '#8B94A3';
      settings.tooltipValueColor = '#FFFFFF';
      settings.tooltipDateColor = '#8B94A3';
      settings.tooltipBackgroundColor = 'rgba(13, 17, 24, 0.94)';
      if (settings.background) {
        settings.background = {...settings.background, type: 'color', color: '#0D1118'};
      }
      if (settings.grid) {
        settings.grid = {
          ...settings.grid,
          backgroundColor: 'transparent',
          borderColor: 'rgba(0, 243, 255, 0.16)'
        };
      }
    }

    for (const datasource of config.datasources || []) {
      for (const dataKey of datasource.dataKeys || []) {
        dataKey.color = apiUsageMetricColor(dataKey.name, dataKey.color);
      }
    }
  }
  return dashboard;
};

export const apiUsageDashboardResolver: ResolveFn<Dashboard> = (
  route: ActivatedRouteSnapshot,
  state: RouterStateSnapshot,
  resourcesService = inject(ResourcesService)
): Observable<Dashboard> => resourcesService.loadJsonResource(apiUsageDashboardJson).pipe(
  map(applyFantikApiUsageTheme)
);

const routes: Routes = [
  {
    path: 'usage',
    component: DashboardViewComponent,
    data: {
      auth: [Authority.TENANT_ADMIN],
      title: 'api-usage.api-usage',
      breadcrumb: {
        menuId: MenuId.api_usage
      }
    },
    resolve: {
      dashboard: apiUsageDashboardResolver
    }
  }
];

@NgModule({
  imports: [RouterModule.forChild(routes)],
  exports: [RouterModule]
})
export class ApiUsageRoutingModule { }
