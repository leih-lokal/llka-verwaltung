import { pageTitle } from 'ember-page-title';
import { Toaster } from '@/components/ui/sonner';

<template>
  {{pageTitle "LLKA-V"}}
  {{outlet}}
  <Toaster @position="bottom-left" />
</template>
